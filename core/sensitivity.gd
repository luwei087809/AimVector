extends RefCounted

# Experimental constants, expressed in degrees per Android coordinate unit.
# Keep the integrator in GDScript float (64 bit). Vector2 is single precision.
var yaw := 0.0
var pitch := 0.0

static func horizontal(dx: float, p: Dictionary) -> float:
	return dx * p.sensitivity * p.calibration * p.horizontal_gain

static func vertical(dy: float, p: Dictionary) -> float:
	return dy * p.sensitivity * p.calibration * p.vertical_percent / 100.0 * p.vertical_gain

func rotate_view(raw: Vector2, p: Dictionary) -> Vector2:
	# User-facing yaw increases clockwise. Android Y increases downwards.
	yaw = wrapf(yaw + horizontal(raw.x, p), -180.0, 180.0)
	pitch = clampf(pitch - vertical(raw.y, p), -p.pitch_limit, p.pitch_limit)
	return Vector2(yaw, pitch)

static func vertical_fov(horizontal: float, aspect: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(horizontal * 0.5)) / aspect))

static func median(values: Array) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	var mid := sorted.size() >> 1
	return (sorted[mid] + sorted[sorted.size() - 1 - mid]) * 0.5

static func recommend(samples: Array, goal: float, p: Dictionary) -> Dictionary:
	if samples.size() != 6:
		return {}
	var distance := median(samples)
	if distance <= 0.0:
		return {}
	var deviations := []
	for v in samples:
		deviations.append(absf(v - distance))
	return {"value": goal / (distance * p.horizontal_gain * p.calibration),
		"distance": distance, "spread": 100.0 * median(deviations) / distance}
