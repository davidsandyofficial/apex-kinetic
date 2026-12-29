class_name LightingRig
extends Node3D

## Manages ProceduralSkyMaterial (Rayleigh/Mie horizon scattering + sun disc),
## DirectionalLight3D PCF soft shadows, ACES Filmic tonemapping, atmospheric depth fog,
## subtle Glow/Bloom, and live Time-of-Day transitions (Morning / Midday / Golden Hour / Twilight / Night).

signal time_of_day_changed(hour: float, night_factor: float)

@export_range(0.0, 24.0, 0.05) var current_hour: float = 17.2

var world_env: WorldEnvironment
var env: Environment
var sky_mat: ProceduralSkyMaterial
var sun_light: DirectionalLight3D
var night_fill_light: DirectionalLight3D

var _mats: ProceduralMaterials
var _terrain: TerrainOcean


func setup(shared_mats: ProceduralMaterials, terrain: TerrainOcean) -> void:
	_mats = shared_mats
	_terrain = terrain

	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 28.0
	sky_mat.sun_curve = 0.09
	sky_mat.sky_curve = 0.16
	sky_mat.ground_curve = 0.08
	sky_mat.sky_energy_multiplier = 1.05

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.ambient_light_sky_contribution = 0.82
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.7
	env.tonemap_white = 4.5
	env.ssr_enabled = true
	env.ssao_enabled = true
	env.sdfgi_enabled = true
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0022
	env.sdfgi_energy = 0.15
	env.sdfgi_cascades = 2
	env.ssr_max_steps = 32

	# Subtle atmospheric depth fog over distant cliffs and ocean
	env.fog_enabled = true
	env.fog_density = 0.0022
	env.fog_aerial_perspective = 0.45
	env.fog_sky_affect = 0.35

	# Subtle Glow/Bloom for track chasing LEDs, station floodlights, and plaza lanterns
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_strength = 0.72
	env.glow_bloom = 0.14
	env.glow_hdr_threshold = 1.08

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	# Primary shadow-casting Sun DirectionalLight3D (single shadow caster for WebGL2 60 FPS)
	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.shadow_enabled = true
	sun_light.shadow_blur = 1.6
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = 190.0
	sun_light.directional_shadow_fade_start = 0.85
	sun_light.shadow_bias = 0.04
	add_child(sun_light)

	# Crisp silvery-blue Moonlight directional light (also serves as subtle sky bounce during day)
	night_fill_light = DirectionalLight3D.new()
	night_fill_light.name = "MoonLight"
	night_fill_light.shadow_enabled = false
	night_fill_light.rotation_degrees = Vector3(-42.0, 142.0, 0.0)
	add_child(night_fill_light)

	set_time_of_day(current_hour)


func set_time_of_day(hour: float) -> void:
	current_hour = fposmod(hour, 24.0)

	# Sun elevation curve: sunrise ~6:00, zenith ~12:30, sunset ~19:00
	var sun_phase: float = (current_hour - 6.0) / 13.0 * PI
	var sun_elev_deg: float = sin(clampf(sun_phase, 0.0, PI)) * 62.0
	if current_hour < 6.0 or current_hour > 19.0:
		sun_elev_deg = -12.0

	var sun_azim_deg: float = lerpf(-78.0, 82.0, clampf((current_hour - 6.0) / 13.0, 0.0, 1.0))
	sun_light.rotation_degrees = Vector3(-maxf(sun_elev_deg, 4.0), sun_azim_deg, 0.0)

	# Compute golden-hour factor and night factor
	var night_factor: float = 0.0
	if current_hour >= 18.0 and current_hour <= 20.5:
		night_factor = smoothstep(18.0, 20.5, current_hour)
	elif current_hour > 20.5 or current_hour < 5.2:
		night_factor = 1.0
	elif current_hour >= 5.2 and current_hour < 7.2:
		night_factor = 1.0 - smoothstep(5.2, 7.2, current_hour)

	var golden_factor: float = 0.0
	if current_hour >= 15.5 and current_hour <= 19.5:
		golden_factor = 1.0 - absf(current_hour - 17.4) / 2.1
		golden_factor = clampf(golden_factor, 0.0, 1.0)
	elif current_hour >= 6.0 and current_hour <= 9.0:
		golden_factor = 1.0 - absf(current_hour - 7.3) / 1.7
		golden_factor = clampf(golden_factor, 0.0, 1.0)

	# Sky palette blending (Day -> Golden Hour -> Clear Moonlit Coastal Night)
	var day_top := Color(0.18, 0.44, 0.80)
	var day_hor := Color(0.62, 0.78, 0.92)
	var gold_top := Color(0.16, 0.30, 0.58)
	var gold_hor := Color(0.95, 0.56, 0.30)
	var night_top := Color(0.05, 0.09, 0.20)
	var night_hor := Color(0.13, 0.21, 0.36)

	var top_col: Color = day_top.lerp(gold_top, golden_factor).lerp(night_top, night_factor)
	var hor_col: Color = day_hor.lerp(gold_hor, golden_factor).lerp(night_hor, night_factor)
	var gnd_col: Color = Color(0.14, 0.18, 0.20).lerp(Color(0.06, 0.09, 0.15), night_factor)

	sky_mat.sky_top_color = top_col
	sky_mat.sky_horizon_color = hor_col
	sky_mat.ground_horizon_color = hor_col.darkened(0.24)
	sky_mat.ground_bottom_color = gnd_col

	# Sun color & energy (balanced for gl_compatibility ACES so whites don't clip)
	var sun_col: Color = Color(1.0, 0.96, 0.90).lerp(Color(1.0, 0.68, 0.38), golden_factor)
	sun_light.light_color = sun_col
	sun_light.light_energy = lerpf(1.18, 0.0, night_factor) * lerpf(1.0, 1.08, golden_factor)

	# Crisp silvery-blue Moonlight for clear nighttime visibility of terrain, coasters & paths
	night_fill_light.light_color = Color(0.58, 0.72, 0.94).lerp(Color(0.70, 0.83, 1.0), night_factor)
	night_fill_light.light_energy = lerpf(0.18, 0.84, night_factor)

	# Moonlit ambient fill so shadowed slopes & architecture stay legible while warm LEDs pop
	env.ambient_light_color = Color(0.32, 0.44, 0.66)
	env.ambient_light_sky_contribution = lerpf(0.84, 0.42, night_factor)
	env.ambient_light_energy = lerpf(0.46, 0.62, night_factor)
	env.fog_light_color = hor_col.lerp(Color(0.14, 0.22, 0.38), night_factor * 0.55)
	env.fog_density = lerpf(0.0019, 0.0023, night_factor)
	env.glow_intensity = lerp(0.12, 0.28, night_factor)
	env.glow_bloom = lerp(0.02, 0.06, night_factor)

	if _mats != null:
		_mats.set_night_factor(night_factor)
	if _terrain != null:
		_terrain.update_ocean_sky_tint(hor_col)

	time_of_day_changed.emit(current_hour, night_factor)


func get_night_factor() -> float:
	if current_hour >= 18.0 and current_hour <= 20.5:
		return smoothstep(18.0, 20.5, current_hour)
	if current_hour > 20.5 or current_hour < 5.2:
		return 1.0
	if current_hour >= 5.2 and current_hour < 7.2:
		return 1.0 - smoothstep(5.2, 7.2, current_hour)
	return 0.0


func get_time_label() -> String:
	var h: int = int(floor(current_hour)) % 24
	var m: int = int((current_hour - floor(current_hour)) * 60.0)
	var period: String = "GOLDEN HOUR"
	if current_hour >= 6.0 and current_hour < 10.5:
		period = "MORNING"
	elif current_hour >= 10.5 and current_hour < 15.8:
		period = "MIDDAY"
	elif current_hour >= 15.8 and current_hour < 18.8:
		period = "GOLDEN HOUR"
	elif current_hour >= 18.8 and current_hour < 20.8:
		period = "TWILIGHT"
	else:
		period = "NIGHT"
	return "%02d:%02d  %s" % [h, m, period]
