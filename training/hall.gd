extends MeshInstance3D

# Static, vertex-colored architecture in one surface. Camera stands at the origin.
var surface := SurfaceTool.new()
var axes := Basis.IDENTITY

# Inlaid lane numbers use the same static geometry as the wall.
func digit(x: float, n: int, floor_z := 0):
	var segments := ["abcdef","bc","abdeg","abcdg","bcfg","acdfg"]
	var positions := [Vector2(0,1),Vector2(0.5,0.5),Vector2(0.5,-0.5),
		Vector2(0,-1),Vector2(-0.5,-0.5),Vector2(-0.5,0.5),Vector2.ZERO]
	for key in segments[n]:
		var i := "abcdefg".find(key)
		var pos: Vector2 = positions[i]
		if floor_z:
			block(Vector3(x+pos.x*0.22,-1.976,floor_z-pos.y*0.18),Vector3(0.24,0.006,0.035) if i in [0,3,6] else Vector3(0.036,0.006,0.19),Color("b0c6d2"))
			continue
		block(Vector3(x+pos.x*0.6,3.16+pos.y*0.6,-17.58),
			Vector3(0.62,0.12,0.025) if i in [0,3,6] else Vector3(0.12,0.60,0.025),numeral)


func block(center: Vector3, dimensions: Vector3, tint: Color):
	for side in range(3):
		var u := axes[(side + 1) % 3] * dimensions[(side + 1) % 3] * 0.5
		var v := axes[(side + 2) % 3] * dimensions[(side + 2) % 3] * 0.5
		for sign_value in [-1.0, 1.0]:
			var normal: Vector3 = axes[side] * sign_value
			var c: Vector3 = axes * center + normal * dimensions[side] * 0.5
			surface.set_normal(normal)
			surface.set_color(tint)
			for pt in [c-u-v,c-u+v,c+u+v,c+u+v,c+u-v,c-u-v]:
				surface.add_vertex(pt)

var numeral := Color("b2cad9")
var variant_id := -1

func build(theme: int, detail: int):
	var key := theme*3+detail
	if variant_id==key:
		return
	var minimal := theme==0
	numeral = Color("506276") if minimal else Color("b2cad9")
	var competitive := detail==0
	var wall: Color = [Color("b5c4cf"),Color("516276"),Color("263241")][theme]
	var base: Color = [Color("667a8a"),Color("263342"),Color("111821")][theme]
	var accent: Color = [Color("1b6070"),Color("64dee1"),Color("fea475")][theme]
	var rail := wall.lerp(base,0.56)
	var lamp := Color("dbf3ff")
	surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	axes = Basis.IDENTITY
	block(Vector3(0,-2.11,0),Vector3(36,0.2,36),base)
	block(Vector3(0,10,0),Vector3(36,0.2,36),rail)
	var stride := 3 if competitive else 2
	for i in range(-18+stride,18,stride):
		var line := base.lerp(wall,0.37)
		block(Vector3(i,-2.004,0),Vector3(0.024,0.003,36),line)
		block(Vector3(0,-2.004,i),Vector3(36,0.003,0.024),line)
	for face in 4:
		var axis := Basis(Vector3.UP,face*PI/2)
		axes = axis
		block(Vector3(0,4,-18),Vector3(36,12,0.4),base)
		for x in range(-16,17,4):
			block(Vector3(x,1.98,-17.78),Vector3(3.965,7.89,0.25),wall)
			block(Vector3(x,7.93,-17.75),Vector3(3.95,3.74,0.4),rail)
			block(Vector3(x,5.71,-17.34),Vector3(4,0.49,0.82),base)
			block(Vector3(x,5.57,-16.91),Vector3(3.6,0.082,0.05),lamp)
			block(Vector3(x,-1.49,-17.36),Vector3(4,1.02,0.65),rail)
			block(Vector3(x,-1.07,-17.02),Vector3(3.96,0.048,0.05),accent)
			if x==0:
				digit(-0.48,0)
				digit(0.48,face+1)
			if not minimal:
				block(Vector3(x,4.76,-17.62),Vector3(3.96,1.38,0.12),rail)
				if abs(x)==8 or abs(x)==16:
					block(Vector3(x,2.95,-17.1),Vector3(0.93,9.9,1.1),base)
					block(Vector3(x,2.1,-16.52),Vector3(0.18,5.22,0.12),rail)
					block(Vector3(x,4.12,-16.45),Vector3(0.09,1.44,0.09),accent)
					axes = axis*Basis(Vector3.RIGHT,PI/4)
					block(Basis(Vector3.RIGHT,-PI/4)*Vector3(x,7.29,-14.73),Vector3(0.9,6.16,0.9),base)
					axes = axis
				if not competitive:
					for j in range(-3,4):
						block(Vector3(x+0.31*j,4.6,-17.53),Vector3(0.10,0.34,0.05),base)
					if detail==2:
						for h in [-0.62,1.63,3.89]:
							block(Vector3(x,h,-17.635),Vector3(3.94,0.018,0.02),rail)
			if face%2==0:
				block(Vector3(x,9.65,-9),Vector3(0.52,0.42,18),base)
				block(Vector3(x,9.42,-9),Vector3(0.25,0.08,15),lamp)
		for side in [-1,1]:
			var pos: float = 4.5*side
			block(Vector3(pos,-1.996,-9),Vector3(0.42,0.006,18),rail)
			block(Vector3(pos,-1.987,-9),Vector3(0.048,0.006,18),accent)
			for i in range(1,17):
				if i%5==0:
					block(Vector3(pos-side*0.54,-1.983,-i),Vector3(1.10,0.005,0.065),accent)
					digit(pos-side*1.57-0.18,int(i/10.0),-i)
					digit(pos-side*1.57+0.18,i%10,-i)
				elif not competitive:
					block(Vector3(pos-side*0.27,-1.983,-i),Vector3(0.29,0.004,0.028),wall)
			if not minimal:
				for split in [-1,1]:
					var pivot := Basis(Vector3.FORWARD,split*side*0.72)
					axes = axis*pivot
					block(pivot.inverse()*Vector3(2.31*side,3.1+0.27*split,-17.6),Vector3(0.72,0.11,0.04),accent)
					axes = axis
		if theme==2:
			for i in 6:
				block(Vector3(0,9.17,-5-i*2),Vector3(9.2,0.32,0.28),rail)
				block(Vector3(0,8.98,-5-i*2),Vector3(6.6,0.045,0.1),accent)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.68 if detail==2 else 1
	if competitive:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.set_material(mat)
	surface.index()
	mesh = surface.commit()
	surface = null
	variant_id = key
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
