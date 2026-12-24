extends "res://training/hall.gd"

# The scale, pillars and label origins are fixed in world space.
func _ready():
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for angle in range(0,360,15):
		axes = Basis(Vector3.UP,-deg_to_rad(angle))
		var major := angle%45==0
		var accent := Color("ff795e") if angle==0 else Color("74eee1")
		block(Vector3(0,-0.8,-10),Vector3(2.65,0.055,0.045),Color("8aa3b8"))
		if major:
			block(Vector3(0,-0.52,-10.2),Vector3(0.56,2.94,0.36),Color("1f3040"))
			block(Vector3(0,-0.43,-9.97),Vector3(0.105,2.55,0.12),accent)
			block(Vector3(0,1.35,-10.12),Vector3(2.1,0.86,0.22),Color("101d2a"))
			var label := Label3D.new()
			label.text = "%s  %d°" % [["北","东北","东","东南","南","西南","西","西北"][angle/45],angle]
			label.font = preload("res://assets/bold.otf")
			label.font_size = 54
			label.pixel_size = 0.006
			label.outline_size = 0
			label.modulate = accent
			label.transform = Transform3D(axes,axes*Vector3(0,1.35,-9.95))
			add_child(label)
		else:
			block(Vector3(0,-0.45,-10),Vector3(0.07,0.7,0.065),Color("d8edf8"))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(mat)
	surface.index()
	mesh = surface.commit()
	surface = null
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
