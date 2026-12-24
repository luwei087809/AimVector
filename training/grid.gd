extends RefCounted

# A plane normal to the original -Z direction. Positions never use camera rotation.
# Extra slots keep an immediate replacement possible even with the crosshair on a slot.
var rng := RandomNumberGenerator.new()
var recent: Array[int] = []
var slots: Array[Vector3] = []
var taken: Array[int] = []
var radius := 0.0
var extent := Vector2.ZERO
var depth := 0.0
var dimensions := Vector2i.ZERO

func prepare(p: Dictionary, screen: Vector2) -> bool:
	slots.clear()
	recent.clear()
	taken.clear()
	var half_x := tan(deg_to_rad(p.horizontal_fov*0.5))
	var half_y := half_x*screen.y/screen.x
	var ratio := sin(atan(half_y*p.diameter*0.01))
	# Reserve room for each silhouette and the upper HUD at the initial orientation.
	var x := minf(tan(deg_to_rad(p.grid_x)),half_x*0.94-ratio*1.5)
	var y := minf(tan(deg_to_rad(p.grid_y)),half_y*0.69-ratio*1.15)
	depth = minf(10.0,1.88/(y+ratio))
	radius = depth*ratio
	extent = Vector2(x,y)*depth
	# Largest projected radius over the rectangle bounds spacing between every pair.
	var gap := 2.1*ratio*sqrt(1.0+x*x+y*y)/(1.0-ratio*ratio)
	dimensions = Vector2i(clampi(1+floori(2*x/gap),1,9),clampi(1+floori(2*y/gap),1,7))
	if dimensions.x*dimensions.y < int(p.grid_count)+1:
		return false
	for ix in dimensions.x:
		for iy in dimensions.y:
			var u := 0.0 if dimensions.x==1 else 2.0*ix/(dimensions.x-1)-1.0
			var v := 0.0 if dimensions.y==1 else 2.0*iy/(dimensions.y-1)-1.0
			slots.append(Vector3(u*extent.x,v*extent.y,-depth))
	taken.resize(int(p.grid_count))
	taken.fill(-1)
	return true

func place(index: int, ray: Vector3) -> Vector3:
	# Reservoir sampling selects uniformly without allocating a temporary candidate list.
	var selected := -1
	var fallback := -1
	var count := 0
	for j in slots.size():
		if j in taken:
			continue
		var point := slots[j]
		if ray.dot(point)>0 and ray.cross(point).length_squared() <= radius*radius:
			continue
		if j in recent:
			if fallback<0 or recent.find(j)<recent.find(fallback):
				fallback = j
			continue
		count += 1
		if rng.randi_range(1,count)==1:
			selected = j
	if selected<0:
		selected = fallback
	if taken[index]>=0:
		recent.append(taken[index])
		if recent.size()>3:
			recent.pop_front()
	assert(selected >= 0, "Grid needs one spare slot")
	taken[index] = selected
	return slots[selected]
