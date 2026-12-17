extends Node
## Smooth, WebGL 2.0-safe Dynamic Time-of-Day controller (Morning / Afternoon / Golden Sunset).
##
## Tweens cozy_sky.gdshader colors, SunLight angle/color/energy, SkyBounceFill,
## distance fog, and warms up neighborhood windows & streetlights at Golden Sunset!

signal time_changed(period_name: String)

enum Period { MORNING, AFTERNOON, SUNSET }

const PRESETS := {
	Period.MORNING: {
		"name": "Fresh Morning",
		"sky_top": Color(0.30, 0.66, 0.96),
		"sky_horizon": Color(0.84, 0.94, 0.99),
		"cloud_lit": Color(1.0, 0.99, 0.98),
		"cloud_shadow": Color(0.76, 0.88, 0.98),
		"sun_rot_deg": Vector3(-34.0, 62.0, 0.0),
		"sun_color": Color(1.0, 0.97, 0.89),
		"sun_energy": 1.18,
		"fill_color": Color(0.72, 0.88, 1.0),
		"fill_energy": 0.28,
		"fog_color": Color(0.82, 0.92, 0.98),
		"window_glow": Color("6f95ad"),
		"window_lift": 0.08,
		"lamp_lift": 0.08,
	},
	Period.AFTERNOON: {
		"name": "Sunny Afternoon",
		"sky_top": Color(0.24, 0.58, 0.92),
		"sky_horizon": Color(0.76, 0.90, 0.99),
		"cloud_lit": Color(1.0, 0.99, 0.96),
		"cloud_shadow": Color(0.76, 0.86, 0.96),
		"sun_rot_deg": Vector3(-45.0, 40.0, 0.0),
		"sun_color": Color(1.0, 0.945, 0.824),
		"sun_energy": 1.30,
		"fill_color": Color(0.66, 0.82, 1.0),
		"fill_energy": 0.24,
		"fog_color": Color(0.76, 0.88, 0.97),
		"window_glow": Color("6f95ad"),
		"window_lift": 0.08,
		"lamp_lift": 0.08,
	},
	Period.SUNSET: {
		"name": "Golden Sunset",
		"sky_top": Color(0.24, 0.30, 0.58),
		"sky_horizon": Color(0.98, 0.62, 0.38),
		"cloud_lit": Color(1.0, 0.82, 0.60),
		"cloud_shadow": Color(0.58, 0.42, 0.56),
		"sun_rot_deg": Vector3(-16.0, -32.0, 0.0),
		"sun_color": Color(1.0, 0.68, 0.36),
		"sun_energy": 1.15,
		"fill_color": Color(0.58, 0.52, 0.82),
		"fill_energy": 0.30,
		"fog_color": Color(0.92, 0.68, 0.52),
		"window_glow": Color("ffcf6e"),
		"window_lift": 0.50,
		"lamp_lift": 0.50,
	},
}

var current_period: Period = Period.AFTERNOON
var _tween: Tween


func get_period_name() -> String:
	return String(PRESETS[current_period]["name"])


func cycle_period(instant: bool = false) -> String:
	var next_idx := (int(current_period) + 1) % 3
	set_period(next_idx as Period, instant)
	return get_period_name()


func set_period(period: Period, instant: bool = false) -> void:
	current_period = period
	var p: Dictionary = PRESETS[period]
	var parent := get_parent()
	if parent == null:
		return

	var env_node := parent.get_node_or_null(^"WorldEnvironment") as WorldEnvironment
	var sun := parent.get_node_or_null(^"SunLight") as DirectionalLight3D
	var fill := parent.get_node_or_null(^"SkyBounceFill") as DirectionalLight3D
	var nb := parent.get_node_or_null(^"Neighborhood")

	var sky_mat: ShaderMaterial = null
	var env: Environment = null
	if env_node and env_node.environment:
		env = env_node.environment
		if env.sky and env.sky.sky_material is ShaderMaterial:
			sky_mat = env.sky.sky_material as ShaderMaterial

	var dur := 0.0 if instant else 1.0
	if _tween and _tween.is_running():
		_tween.kill()

	if dur <= 0.0:
		_apply_instant(p, sky_mat, env, sun, fill)
	else:
		_tween = create_tween().set_parallel(true).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		if sky_mat:
			_tween.tween_property(sky_mat, ^"shader_parameter/sky_top_color", p["sky_top"], dur)
			_tween.tween_property(sky_mat, ^"shader_parameter/sky_horizon_color", p["sky_horizon"], dur)
			_tween.tween_property(sky_mat, ^"shader_parameter/cloud_lit_color", p["cloud_lit"], dur)
			_tween.tween_property(sky_mat, ^"shader_parameter/cloud_shadow_color", p["cloud_shadow"], dur)
		if env:
			_tween.tween_property(env, ^"fog_light_color", p["fog_color"], dur)
		if sun:
			_tween.tween_property(sun, ^"rotation_degrees", p["sun_rot_deg"], dur)
			_tween.tween_property(sun, ^"light_color", p["sun_color"], dur)
			_tween.tween_property(sun, ^"light_energy", p["sun_energy"], dur)
		if fill:
			_tween.tween_property(fill, ^"light_color", p["fill_color"], dur)
			_tween.tween_property(fill, ^"light_energy", p["fill_energy"], dur)

	# Warm up house windows & streetlights at Golden Sunset!
	if nb and "_mat_cache" in nb:
		var cache: Dictionary = nb._mat_cache
		if cache.has("glass"):
			var gm_mat: ShaderMaterial = cache["glass"]
			gm_mat.set_shader_parameter(&"albedo_color", p["window_glow"])
			gm_mat.set_shader_parameter(&"shadow_lift", p["window_lift"])
		if cache.has("lamp_glow"):
			var lm_mat: ShaderMaterial = cache["lamp_glow"]
			lm_mat.set_shader_parameter(&"shadow_lift", p["lamp_lift"])

	time_changed.emit(get_period_name())


func _apply_instant(p: Dictionary, sky_mat: ShaderMaterial, env: Environment,
		sun: DirectionalLight3D, fill: DirectionalLight3D) -> void:
	if sky_mat:
		sky_mat.set_shader_parameter(&"sky_top_color", p["sky_top"])
		sky_mat.set_shader_parameter(&"sky_horizon_color", p["sky_horizon"])
		sky_mat.set_shader_parameter(&"cloud_lit_color", p["cloud_lit"])
		sky_mat.set_shader_parameter(&"cloud_shadow_color", p["cloud_shadow"])
	if env:
		env.fog_light_color = p["fog_color"]
	if sun:
		sun.rotation_degrees = p["sun_rot_deg"]
		sun.light_color = p["sun_color"]
		sun.light_energy = p["sun_energy"]
	if fill:
		fill.light_color = p["fill_color"]
		fill.light_energy = p["fill_energy"]
