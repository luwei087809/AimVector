extends RefCounted

# Rendering scale is only applied to 3D. Input stays in screen_relative units.
var bridge
var hz := 0.0
var peak := 0.0
var next_sample := 0
var fps := -1
var quality := -1

static func scale_for(limit: int, preset: int) -> float:
	if preset == 1:
		return 1.0
	if preset == 2:
		return 0.65
	if limit == 0 or limit >= 144:
		return 0.70
	return 0.80 if limit >= 120 else 1.0

func apply(window: Window, p: Dictionary, force := false):
	var changed: bool = force or fps != p.fps
	fps = p.fps
	quality = p.quality
	Engine.max_fps = fps
	var scale_3d: float = p.render_pct*0.01 if quality==3 else scale_for(fps,quality)
	if not is_equal_approx(scale_3d,window.scaling_3d_scale):
		window.scaling_3d_scale = scale_3d
	var aa: int = int(p.aa) if quality in [1,3] else 0
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":
		aa = 0
	if window.msaa_3d!=aa:
		window.msaa_3d = aa
	if not changed or not Engine.has_singleton("AndroidRuntime"):
		return
	var activity = Engine.get_singleton("AndroidRuntime").getActivity()
	if activity == null:
		return
	if OS.has_feature("aimbridge_refresh"):
		if bridge == null:
			bridge = JavaClassWrapper.wrap("org.aimbridge.display.Refresh")
		if bridge != null:
			bridge.request(activity,fps)
			if JavaClassWrapper.get_exception() == null:
				return
	# Direct editor exports with the standard template still use the Android 11+ API.
	if not activity.has_java_method("getGodot"):
		return
	var instance = activity.getGodot()
	if instance == null:
		return
	var renderer = instance.getRenderView()
	if renderer == null:
		return
	var surface = renderer.getView().getHolder().getSurface()
	if surface != null and surface.isValid() and surface.has_java_method("setFrameRate"):
		surface.setFrameRate(float(fps if fps > 0 else 165),0)
		if JavaClassWrapper.get_exception() != null:
			push_warning("Surface frame rate request failed")

func sample() -> bool:
	var now := Time.get_ticks_msec()
	if now < next_sample or DisplayServer.get_name() == "headless":
		return false
	next_sample = now + 500
	hz = DisplayServer.screen_get_refresh_rate()
	if bridge != null:
		peak = bridge.peakHz()
	return true

func status() -> String:
	var current := "%.1f Hz" % hz if hz > 0 else "未知"
	var highest := "    同分辨率最高 %.0f Hz" % peak if peak > 0 else ""
	return "系统报告 " + current + highest
