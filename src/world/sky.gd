@tool
extends Node3D
## Sun, sky, weather and air over the Pool Malebo.

signal thunder

enum Weather { CLEAR, CLOUDY, HAZE, STORM }

@export_range(0.0, 24.0, 0.05) var hour := 7.4:
	set(v):
		hour = fposmod(v, 24.0)
		_apply()
@export var weather := Weather.CLEAR:
	set(v):
		weather = v
		if Engine.is_editor_hint():
			_now = LOOKS[v].duplicate()
		_apply()
## Real minutes for a full day. 0 stops the clock.
@export_range(0, 120) var day_minutes := 40.0
## Lets the weather change by itself.
@export var changing := true

## cover, haze, storm, rain, chop, wind
const LOOKS := {
	Weather.CLEAR: [0.46, 0.35, 0.0, 0.0, 0.24, 0.35],
	Weather.CLOUDY: [0.72, 0.55, 0.12, 0.0, 0.38, 0.55],
	Weather.HAZE: [0.30, 1.35, 0.0, 0.0, 0.14, 0.20],
	Weather.STORM: [1.0, 1.0, 1.0, 1.0, 0.95, 1.0]}
const NAMES := {Weather.CLEAR: "Ciel clair", Weather.CLOUDY: "Nuageux", Weather.HAZE: "Brume", Weather.STORM: "Orage"}

var env := Environment.new()
var night := 0.0
var _now: Array = LOOKS[Weather.CLEAR].duplicate()
var _sky := ShaderMaterial.new()
var _sun := DirectionalLight3D.new()
var _rain: GPUParticles3D
var _next_change := 260.0
var _flash := 0.0
var _bolt := 8.0
var _sky_clock := 0.0

func _ready() -> void:
	_now = LOOKS[weather].duplicate()
	_sky.shader = preload("res://src/world/sky.gdshader")
	_sky.set_shader_parameter("noise", preload("res://assets/tex/noise.png"))
	var s := Sky.new()
	s.sky_material = _sky
	s.radiance_size = Sky.RADIANCE_SIZE_256
	s.process_mode = Sky.PROCESS_MODE_REALTIME
	env.background_mode = Environment.BG_SKY
	env.sky = s
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.7
	env.ssr_enabled = true
	env.ssr_max_steps = 72
	env.ssr_fade_in = 0.08
	env.ssr_fade_out = 1.5
	env.ssr_depth_tolerance = 0.6
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.0
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_sun_scatter = 0.18
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.55
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.06
	var w := WorldEnvironment.new()
	w.environment = env
	add_child(w)
	_sun.shadow_enabled = true
	_sun.light_angular_distance = 0.53
	_sun.directional_shadow_max_distance = 260.0
	_sun.directional_shadow_split_1 = 0.06
	_sun.directional_shadow_split_2 = 0.17
	_sun.directional_shadow_split_3 = 0.42
	_sun.directional_shadow_blend_splits = true
	_sun.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_sun)
	_rain = _make_rain()
	add_child(_rain)
	_apply()

## How far shadows are drawn, in metres.
func shadow_reach(m: float) -> void:
	_sun.directional_shadow_max_distance = m

func sun_vector() -> Vector3:
	# Four degrees south of the equator: up in the east at six, almost overhead at noon
	var a := (hour - 6.0) / 24.0 * TAU
	return Vector3(cos(a), sin(a) * 0.985, -0.17 - 0.06 * sin(a)).normalized()

func _apply() -> void:
	if not is_inside_tree() or not _sun.is_inside_tree():
		return
	var s := sun_vector()
	var up := s.y
	night = smoothstep(0.10, -0.10, up)
	var storm: float = _now[2]
	var low := smoothstep(0.0, 0.42, up)
	var moon := up < -0.07
	var from := s if not moon else Vector3(-s.x * 0.8, 0.62, 0.38).normalized()
	_sun.look_at_from_position(Vector3.ZERO, -from, Vector3.UP if absf(from.y) < 0.98 else Vector3.RIGHT)
	_sun.light_color = Color(0.62, 0.74, 1.0) if moon else Color(1.0, 0.60, 0.34).lerp(Color(1.0, 0.95, 0.87), low)
	_sun.light_energy = (0.11 if moon else smoothstep(-0.05, 0.22, up) * 1.75) * lerpf(1.0, 0.12, storm) * lerpf(1.0, 0.72, clampf(_now[1] - 0.4, 0, 1)) * lerpf(1.0, 0.75, clampf(_now[0] - 0.45, 0, 1))
	env.ambient_light_energy = lerpf(1.0, 1.7, night)
	env.background_energy_multiplier = 1.0
	env.fog_density = lerpf(0.00006, 0.0011, clampf((_now[1] - 0.2) / 1.4, 0, 1)) + 0.0012 * _now[3]
	var air := Color(0.62, 0.71, 0.80).lerp(Color(0.95, 0.60, 0.38), (1.0 - low) * (1.0 - night) * 0.6).lerp(Color(0.46, 0.50, 0.54), storm)
	env.fog_light_color = air
	env.fog_light_energy = lerpf(0.72, 0.02, night) * lerpf(0.55, 1.0, low) * lerpf(1.0, 0.55, storm)
	_sky.set_shader_parameter("sun", s)
	_sky.set_shader_parameter("cloud_cover", _now[0])
	_sky.set_shader_parameter("haze", _now[1])
	_sky.set_shader_parameter("storm", storm)
	_rain.emitting = _now[3] > 0.15
	_rain.amount_ratio = clampf(_now[3], 0.05, 1.0)
	River.chop = _now[4]
	RenderingServer.global_shader_parameter_set("rain", _now[3])
	RenderingServer.global_shader_parameter_set("night", night)
	RenderingServer.global_shader_parameter_set("sun_dir", s)
	RenderingServer.global_shader_parameter_set("wind", _now[5])

func rain() -> float:
	return _now[3]

func _process(dt: float) -> void:
	_sky_clock += dt * (1.0 + 2.0 * _now[2])
	_sky.set_shader_parameter("clock", _sky_clock)
	if Engine.is_editor_hint():
		return
	if day_minutes > 0.0:
		hour += dt * 24.0 / (day_minutes * 60.0)
	var goal: Array = LOOKS[weather]
	for i in goal.size():
		_now[i] = move_toward(_now[i], goal[i], dt / 45.0)
	if changing:
		_next_change -= dt
		if _next_change < 0.0:
			_next_change = randf_range(200, 420)
			# Storms come in the afternoon
			var stormy := 0.34 if hour > 13.0 and hour < 19.0 else 0.08
			var r := randf()
			weather = Weather.STORM if r < stormy else (Weather.CLOUDY if r < 0.45 else (Weather.HAZE if r < 0.62 and hour < 10.0 else Weather.CLEAR))
			if weather == Weather.STORM:
				_next_change = randf_range(110, 190)
	_flash = maxf(0.0, _flash - dt * 4.0)
	if _now[2] > 0.7:
		_bolt -= dt
		if _bolt < 0.0:
			_bolt = randf_range(6, 19)
			_flash = 1.0
			thunder.emit()
	_sky.set_shader_parameter("flash", _flash * _flash)
	var cam := get_viewport().get_camera_3d()
	if cam:
		_rain.global_position = cam.global_position + Vector3(0, 9, 0)

func _make_rain() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 5000
	p.lifetime = 0.9
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-30, -25, -30), Vector3(60, 45, 60))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(24, 3, 24)
	m.direction = Vector3(0.12, -1, 0.04)
	m.spread = 2.0
	m.initial_velocity_min = 17.0
	m.initial_velocity_max = 21.0
	m.gravity = Vector3.ZERO
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.012, 0.62)
	var s := StandardMaterial3D.new()
	s.albedo_color = Color(0.72, 0.78, 0.84, 0.26)
	s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	q.material = s
	p.draw_pass_1 = q
	p.emitting = false
	return p
