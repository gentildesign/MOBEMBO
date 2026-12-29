class_name Quality
extends RefCounted
## Graphics presets, from a laptop without a graphics card to a recent one.

const NAMES: Array[String] = ["Léger", "Moyen", "Élevé", "Cinéma"]

static func apply(tree: SceneTree, sky: Node3D) -> void:
	var q: int = Game.settings.quality
	var v := tree.root
	var env: Environment = sky.env
	sky.shadow_reach([90.0, 160.0, 260.0, 340.0][q])
	v.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if q in [1, 2] else Viewport.SCALING_3D_MODE_BILINEAR
	v.scaling_3d_scale = [0.67, 0.77, 1.0, 1.0][q]
	if q == 2:
		v.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	v.use_taa = q >= 2
	v.mesh_lod_threshold = [4.0, 2.0, 1.0, 0.7][q]
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096, 8192][q], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([0, 2, 3, 4][q])
	env.ssr_enabled = q >= 1
	env.ssr_max_steps = [16, 40, 72, 128][q]
	env.ssao_enabled = q >= 1
	env.glow_enabled = q >= 1
	env.sdfgi_enabled = q >= 3
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 5
	env.sdfgi_min_cell_size = 0.4
	env.volumetric_fog_enabled = q >= 3
	env.volumetric_fog_density = 0.0012
	env.volumetric_fog_length = 420.0
	env.volumetric_fog_sky_affect = 0.0
	if DisplayServer.get_name() != "headless":
		var full: bool = Game.settings.fullscreen
		var now := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		if full != now:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)
