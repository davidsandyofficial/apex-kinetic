class_name ProceduralMaterials
extends RefCounted

## Shared procedural PBR material registry using FastNoiseLite & procedural ImageTexture
## albedo/normal/roughness maps. All materials are WebGL2 / gl_compatibility safe
## and cached once at startup.

var rail_steel: StandardMaterial3D
var spine_crimson: StandardMaterial3D
var spine_titanium: StandardMaterial3D
var support_steel: StandardMaterial3D
var steel_flange: StandardMaterial3D
var concrete_footer: StandardMaterial3D
var catwalk_metal: StandardMaterial3D
var walkway_cobble: StandardMaterial3D
var plaza_asphalt: StandardMaterial3D
var stone_curb: StandardMaterial3D
var arch_glass: StandardMaterial3D
var arch_timber: StandardMaterial3D
var arch_slatted_timber: StandardMaterial3D
var arch_white_steel: StandardMaterial3D
var arch_dark_steel: StandardMaterial3D
var bark_mat: StandardMaterial3D
var rock_boulder_mat: StandardMaterial3D
var track_led_mat: StandardMaterial3D
var warm_led_trim: StandardMaterial3D
var lantern_glow_mat: StandardMaterial3D
var station_light_mat: StandardMaterial3D
var ghost_valid_mat: StandardMaterial3D
var ghost_invalid_mat: StandardMaterial3D
var heatmap_mat: StandardMaterial3D
var fountain_water_mat: StandardMaterial3D
var fountain_led_cyan: StandardMaterial3D
var fountain_led_warm: StandardMaterial3D
var stanchion_rope_mat: StandardMaterial3D
var copper_brake_mat: StandardMaterial3D

var _noise_fine: NoiseTexture2D
var _noise_rough: NoiseTexture2D
var _noise_concrete: NoiseTexture2D
var _noise_bark: NoiseTexture2D
var _noise_rock: NoiseTexture2D
var _cobble_albedo: ImageTexture
var _cobble_normal: ImageTexture
var _paver_albedo: ImageTexture
var _paver_normal: ImageTexture
var _slat_albedo: ImageTexture
var _slat_normal: ImageTexture


func _init(defer_build: bool = false) -> void:
	if not defer_build:
		build_step_noise()
		build_step_pavers()
		build_step_timber_and_materials()


func build_step_noise() -> void:
	_build_noise_textures()


func build_step_pavers() -> void:
	_build_procedural_paver_textures()


func build_step_timber_and_materials() -> void:
	_build_slatted_timber_textures()
	_build_materials()


func _make_noise_tex(freq: float, octaves: int, as_normal: bool, bump_strength: float = 3.0) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	n.seed = int(freq * 10000.0) + octaves * 17
	var tex := NoiseTexture2D.new()
	tex.width = 64
	tex.height = 64
	tex.seamless = true
	tex.noise = n
	if as_normal:
		tex.as_normal_map = true
		tex.bump_strength = bump_strength
	return tex


func _build_noise_textures() -> void:
	_noise_fine = _make_noise_tex(0.11, 2, true, 2.2)
	_noise_rough = _make_noise_tex(0.07, 2, false)
	_noise_concrete = _make_noise_tex(0.075, 3, true, 5.2)
	_noise_rock = _make_noise_tex(0.09, 3, true, 6.8)
	_noise_bark = _make_noise_tex(0.14, 2, true, 5.8)


func _build_procedural_paver_textures() -> void:
	## Generates crisp 64x64 seamless cobblestone & architectural stone paver
	## albedo + tangent-space normal maps directly via PackedByteArray (fast in WebGL2/WASM).
	var sz: int = 64
	var cob_bytes := PackedByteArray()
	cob_bytes.resize(sz * sz * 3)
	var cob_h := PackedFloat32Array()
	cob_h.resize(sz * sz)

	var pav_bytes := PackedByteArray()
	pav_bytes.resize(sz * sz * 3)
	var pav_h := PackedFloat32Array()
	pav_h.resize(sz * sz)

	for y in range(sz):
		var row: int = y >> 3
		var row_off: int = (row & 1) * 8
		var ly: int = y & 7
		var edge_y: float = float(mini(ly, 7 - ly))

		var prow: int = y >> 4
		var prow_off: int = (prow & 1) * 8
		var ply: int = y & 15
		var pedge_y: float = float(mini(ply, 15 - ply))

		var row_base: int = y * sz
		for x in range(sz):
			var idx: int = row_base + x
			var bidx: int = idx * 3

			# 1. Running-bond cobblestone blocks (8x16 grid with staggered rows)
			var sx: int = (x + row_off) & 63
			var col: int = sx >> 4
			var lx: int = sx & 15
			var edge_x: float = float(mini(lx, 15 - lx))

			var hash_v: float = fposmod(sin(float(row * 127 + col * 311)) * 43758.5453, 1.0)
			var grain: float = fposmod(sin(float(x * 19 + y * 37)) * 12413.17, 1.0) * 0.08
			var mortar: float = clampf(minf(edge_x, edge_y) / 1.35, 0.0, 1.0)

			var stone_base: float = 0.36 + hash_v * 0.16 + grain
			var warm_tint: float = (hash_v - 0.5) * 0.05
			cob_bytes[bidx] = int(clampf(lerpf(0.19, stone_base + warm_tint, mortar), 0.0, 1.0) * 255.0)
			cob_bytes[bidx + 1] = int(clampf(lerpf(0.19, stone_base + warm_tint * 0.4, mortar), 0.0, 1.0) * 255.0)
			cob_bytes[bidx + 2] = int(clampf(lerpf(0.20, stone_base - warm_tint * 0.6, mortar), 0.0, 1.0) * 255.0)
			cob_h[idx] = mortar * (0.78 + hash_v * 0.14 + grain)

			# 2. Architectural large-format slate plaza pavers (4x4 slabs with clean bevels)
			var psx: int = (x + prow_off) & 63
			var pcol: int = psx >> 4
			var plx: int = psx & 15
			var phash: float = fposmod(sin(float(prow * 91 + pcol * 257)) * 27183.71, 1.0)
			var pmortar: float = clampf(minf(float(mini(plx, 15 - plx)), pedge_y) / 1.15, 0.0, 1.0)
			var pbase: float = 0.30 + phash * 0.09 + grain * 0.5
			pav_bytes[bidx] = int(clampf(lerpf(0.15, pbase * 0.96, pmortar), 0.0, 1.0) * 255.0)
			pav_bytes[bidx + 1] = int(clampf(lerpf(0.16, pbase * 0.99, pmortar), 0.0, 1.0) * 255.0)
			pav_bytes[bidx + 2] = int(clampf(lerpf(0.18, pbase * 1.04, pmortar), 0.0, 1.0) * 255.0)
			pav_h[idx] = pmortar * (0.85 + phash * 0.08 + grain * 0.3)

	var cob_a := Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, cob_bytes)
	var pav_a := Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, pav_bytes)
	cob_a.generate_mipmaps()
	pav_a.generate_mipmaps()
	_cobble_albedo = ImageTexture.create_from_image(cob_a)
	_paver_albedo = ImageTexture.create_from_image(pav_a)
	_cobble_normal = _height_to_normal_texture(cob_h, sz, 3.6)
	_paver_normal = _height_to_normal_texture(pav_h, sz, 2.8)


func _build_slatted_timber_textures() -> void:
	## Generates warm alpine cedar slatted soffit albedo + normal textures via PackedByteArray.
	var sz: int = 64
	var bytes := PackedByteArray()
	bytes.resize(sz * sz * 3)
	var hmap := PackedFloat32Array()
	hmap.resize(sz * sz)

	for y in range(sz):
		var slat_idx: int = y >> 2
		var ly: int = y & 3
		var slat_hash: float = fposmod(sin(float(slat_idx * 73)) * 19283.4, 1.0)
		var groove: float = 0.0 if ly == 0 else 1.0
		var row_base: int = y * sz
		for x in range(sz):
			var idx: int = row_base + x
			var bidx: int = idx * 3
			var wood_grain: float = sin(float(x) * 0.28 + slat_hash * 12.0) * 0.04 + sin(float(x) * 0.84 + float(y) * 1.4) * 0.02
			var base_r: float = 0.52 + slat_hash * 0.10 + wood_grain
			var base_g: float = 0.31 + slat_hash * 0.06 + wood_grain * 0.7
			var base_b: float = 0.16 + slat_hash * 0.03 + wood_grain * 0.4
			bytes[bidx] = int(clampf(lerpf(0.10, base_r, groove), 0.0, 1.0) * 255.0)
			bytes[bidx + 1] = int(clampf(lerpf(0.06, base_g, groove), 0.0, 1.0) * 255.0)
			bytes[bidx + 2] = int(clampf(lerpf(0.04, base_b, groove), 0.0, 1.0) * 255.0)
			hmap[idx] = groove * (0.88 + wood_grain)

	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, bytes)
	img.generate_mipmaps()
	_slat_albedo = ImageTexture.create_from_image(img)
	_slat_normal = _height_to_normal_texture(hmap, sz, 4.2)


func _height_to_normal_texture(hmap: PackedFloat32Array, sz: int, strength: float) -> ImageTexture:
	var nbytes := PackedByteArray()
	nbytes.resize(sz * sz * 3)
	var mask: int = sz - 1
	for y in range(sz):
		var ym: int = ((y - 1) & mask) * sz
		var yp: int = ((y + 1) & mask) * sz
		var y0: int = y * sz
		for x in range(sz):
			var xm: int = (x - 1) & mask
			var xp: int = (x + 1) & mask
			var dx: float = (hmap[y0 + xp] - hmap[y0 + xm]) * strength
			var dy: float = (hmap[yp + x] - hmap[ym + x]) * strength
			var inv_len: float = 1.0 / sqrt(dx * dx + dy * dy + 1.0)
			var bidx: int = (y0 + x) * 3
			nbytes[bidx] = int(clampf((-dx * inv_len) * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			nbytes[bidx + 1] = int(clampf((-dy * inv_len) * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			nbytes[bidx + 2] = int(clampf((inv_len) * 0.5 + 0.5, 0.0, 1.0) * 255.0)
	var nimg := Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, nbytes)
	nimg.generate_mipmaps()
	return ImageTexture.create_from_image(nimg)


func _build_materials() -> void:
	# Brushed steel running surface on top of tubular rails
	rail_steel = StandardMaterial3D.new()
	rail_steel.albedo_color = Color(0.86, 0.89, 0.92)
	rail_steel.metallic = 0.90
	rail_steel.roughness = 0.22
	rail_steel.normal_enabled = true
	rail_steel.normal_texture = _noise_fine
	rail_steel.normal_scale = 0.22

	# Glossy powder-coated deep crimson box spine / main rails
	spine_crimson = StandardMaterial3D.new()
	spine_crimson.albedo_color = Color(0.70, 0.11, 0.14)
	spine_crimson.metallic = 0.45
	spine_crimson.roughness = 0.26
	spine_crimson.normal_enabled = true
	spine_crimson.normal_texture = _noise_fine
	spine_crimson.normal_scale = 0.18

	# Powder-coated brushed titanium for custom coasters / cross-ties / pendulum arm
	spine_titanium = StandardMaterial3D.new()
	spine_titanium.albedo_color = Color(0.62, 0.66, 0.71)
	spine_titanium.metallic = 0.78
	spine_titanium.roughness = 0.28
	spine_titanium.normal_enabled = true
	spine_titanium.normal_texture = _noise_fine
	spine_titanium.normal_scale = 0.26

	# Structural support columns (matte-charcoal galvanized metallic steel)
	support_steel = StandardMaterial3D.new()
	support_steel.albedo_color = Color(0.22, 0.25, 0.29)
	support_steel.metallic = 0.72
	support_steel.roughness = 0.36
	support_steel.normal_enabled = true
	support_steel.normal_texture = _noise_fine
	support_steel.normal_scale = 0.32

	# Bolted steel base flanges, collar brackets & dark structural connectors
	steel_flange = StandardMaterial3D.new()
	steel_flange.albedo_color = Color(0.14, 0.16, 0.19)
	steel_flange.metallic = 0.82
	steel_flange.roughness = 0.30
	steel_flange.normal_enabled = true
	steel_flange.normal_texture = _noise_fine
	steel_flange.normal_scale = 0.35

	# Textured weathered architectural concrete footers
	concrete_footer = StandardMaterial3D.new()
	concrete_footer.albedo_color = Color(0.54, 0.53, 0.50)
	concrete_footer.metallic = 0.0
	concrete_footer.roughness = 0.86
	concrete_footer.normal_enabled = true
	concrete_footer.normal_texture = _noise_concrete
	concrete_footer.normal_scale = 0.82
	concrete_footer.uv1_triplanar = true
	concrete_footer.uv1_scale = Vector3(0.45, 0.45, 0.45)

	# Galvanized catwalk stairs & safety handrails
	catwalk_metal = StandardMaterial3D.new()
	catwalk_metal.albedo_color = Color(0.48, 0.51, 0.55)
	catwalk_metal.metallic = 0.76
	catwalk_metal.roughness = 0.44
	catwalk_metal.normal_enabled = true
	catwalk_metal.normal_texture = _noise_fine
	catwalk_metal.normal_scale = 0.38

	# Textured cobblestone PBR walkway pavers
	walkway_cobble = StandardMaterial3D.new()
	walkway_cobble.albedo_color = Color(0.95, 0.93, 0.90)
	walkway_cobble.albedo_texture = _cobble_albedo
	walkway_cobble.metallic = 0.04
	walkway_cobble.roughness = 0.58
	walkway_cobble.normal_enabled = true
	walkway_cobble.normal_texture = _cobble_normal
	walkway_cobble.normal_scale = 0.95
	walkway_cobble.uv1_triplanar = true
	walkway_cobble.uv1_scale = Vector3(0.35, 0.35, 0.35)

	# Large-format architectural slate plaza pavers
	plaza_asphalt = StandardMaterial3D.new()
	plaza_asphalt.albedo_color = Color(0.94, 0.96, 0.98)
	plaza_asphalt.albedo_texture = _paver_albedo
	plaza_asphalt.metallic = 0.06
	plaza_asphalt.roughness = 0.44
	plaza_asphalt.normal_enabled = true
	plaza_asphalt.normal_texture = _paver_normal
	plaza_asphalt.normal_scale = 0.85
	plaza_asphalt.uv1_triplanar = true
	plaza_asphalt.uv1_scale = Vector3(0.28, 0.28, 0.28)

	# Raised dressed granite stone curbs & leveled walkway plinths
	stone_curb = StandardMaterial3D.new()
	stone_curb.albedo_color = Color(0.58, 0.57, 0.54)
	stone_curb.metallic = 0.02
	stone_curb.roughness = 0.78
	stone_curb.normal_enabled = true
	stone_curb.normal_texture = _noise_concrete
	stone_curb.normal_scale = 0.65
	stone_curb.uv1_triplanar = true
	stone_curb.uv1_scale = Vector3(0.5, 0.5, 0.5)

	# Sleek tinted alpine-coastal architectural glass
	arch_glass = StandardMaterial3D.new()
	arch_glass.albedo_color = Color(0.36, 0.58, 0.72, 0.46)
	arch_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	arch_glass.metallic = 0.28
	arch_glass.roughness = 0.06

	# Warm resort cedar timber decks & benches
	arch_timber = StandardMaterial3D.new()
	arch_timber.albedo_color = Color(0.52, 0.33, 0.19)
	arch_timber.metallic = 0.0
	arch_timber.roughness = 0.68
	arch_timber.normal_enabled = true
	arch_timber.normal_texture = _noise_fine
	arch_timber.normal_scale = 0.35

	# Warm slatted cedar timber ceiling soffits
	arch_slatted_timber = StandardMaterial3D.new()
	arch_slatted_timber.albedo_color = Color(1.0, 0.96, 0.90)
	arch_slatted_timber.albedo_texture = _slat_albedo
	arch_slatted_timber.metallic = 0.0
	arch_slatted_timber.roughness = 0.64
	arch_slatted_timber.normal_enabled = true
	arch_slatted_timber.normal_texture = _slat_normal
	arch_slatted_timber.normal_scale = 0.90
	arch_slatted_timber.uv1_triplanar = true
	arch_slatted_timber.uv1_scale = Vector3(0.45, 0.45, 0.45)

	# Brushed light architectural steel trim
	arch_white_steel = StandardMaterial3D.new()
	arch_white_steel.albedo_color = Color(0.76, 0.79, 0.82)
	arch_white_steel.metallic = 0.52
	arch_white_steel.roughness = 0.30

	# Sleek dark anthracite steel architectural frames
	arch_dark_steel = StandardMaterial3D.new()
	arch_dark_steel.albedo_color = Color(0.14, 0.17, 0.21)
	arch_dark_steel.metallic = 0.78
	arch_dark_steel.roughness = 0.28
	arch_dark_steel.normal_enabled = true
	arch_dark_steel.normal_texture = _noise_fine
	arch_dark_steel.normal_scale = 0.22

	# Textured coastal pine bark
	bark_mat = StandardMaterial3D.new()
	bark_mat.albedo_color = Color(0.24, 0.16, 0.10)
	bark_mat.metallic = 0.0
	bark_mat.roughness = 0.92
	bark_mat.normal_enabled = true
	bark_mat.normal_texture = _noise_bark
	bark_mat.normal_scale = 1.1
	bark_mat.uv1_triplanar = true
	bark_mat.uv1_scale = Vector3(0.55, 0.35, 0.55)

	# Mossy coastal granite boulder PBR material (multiplied by vertex moss tint)
	rock_boulder_mat = StandardMaterial3D.new()
	rock_boulder_mat.vertex_color_use_as_albedo = true
	rock_boulder_mat.metallic = 0.02
	rock_boulder_mat.roughness = 0.84
	rock_boulder_mat.normal_enabled = true
	rock_boulder_mat.normal_texture = _noise_rock
	rock_boulder_mat.normal_scale = 1.15
	rock_boulder_mat.uv1_triplanar = true
	rock_boulder_mat.uv1_scale = Vector3(0.45, 0.45, 0.45)

	# Emissive cyan track accent LEDs (brightens dynamically at twilight/night)
	track_led_mat = StandardMaterial3D.new()
	track_led_mat.albedo_color = Color(0.18, 0.88, 1.0)
	track_led_mat.emission_enabled = true
	track_led_mat.emission = Color(0.12, 0.82, 1.0)
	track_led_mat.emission_energy_multiplier = 1.4

	# Subtle warm 2700K architectural LED trim along station eaves, coaster spine & pavilions
	warm_led_trim = StandardMaterial3D.new()
	warm_led_trim.albedo_color = Color(1.0, 0.88, 0.66)
	warm_led_trim.emission_enabled = true
	warm_led_trim.emission = Color(1.0, 0.76, 0.42)
	warm_led_trim.emission_energy_multiplier = 1.15

	# Warm plaza lantern diffusers
	lantern_glow_mat = StandardMaterial3D.new()
	lantern_glow_mat.albedo_color = Color(1.0, 0.88, 0.66)
	lantern_glow_mat.emission_enabled = true
	lantern_glow_mat.emission = Color(1.0, 0.76, 0.40)
	lantern_glow_mat.emission_energy_multiplier = 1.4

	# Station interior floodlights / signage backing glow
	station_light_mat = StandardMaterial3D.new()
	station_light_mat.albedo_color = Color(1.0, 0.94, 0.82)
	station_light_mat.emission_enabled = true
	station_light_mat.emission = Color(1.0, 0.88, 0.68)
	station_light_mat.emission_energy_multiplier = 1.2

	# Builder ghost materials
	ghost_valid_mat = StandardMaterial3D.new()
	ghost_valid_mat.albedo_color = Color(0.16, 0.88, 0.96, 0.45)
	ghost_valid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_valid_mat.emission_enabled = true
	ghost_valid_mat.emission = Color(0.10, 0.75, 0.95)
	ghost_valid_mat.emission_energy_multiplier = 0.8
	ghost_valid_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	ghost_invalid_mat = StandardMaterial3D.new()
	ghost_invalid_mat.albedo_color = Color(0.95, 0.22, 0.22, 0.48)
	ghost_invalid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_invalid_mat.emission_enabled = true
	ghost_invalid_mat.emission = Color(0.95, 0.18, 0.18)
	ghost_invalid_mat.emission_energy_multiplier = 0.9
	ghost_invalid_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Vertex-colored telemetry heatmap material
	heatmap_mat = StandardMaterial3D.new()
	heatmap_mat.vertex_color_use_as_albedo = true
	heatmap_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	heatmap_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Modern promenade fountain water surface (translucent aquamarine with crisp specular sheen)
	fountain_water_mat = StandardMaterial3D.new()
	fountain_water_mat.albedo_color = Color(0.14, 0.66, 0.78, 0.68)
	fountain_water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fountain_water_mat.metallic = 0.14
	fountain_water_mat.roughness = 0.06
	fountain_water_mat.emission_enabled = true
	fountain_water_mat.emission = Color(0.08, 0.58, 0.72)
	fountain_water_mat.emission_energy_multiplier = 0.25

	# Underwater fountain LED rings (cyan + warm amber, glowing vibrantly at Twilight & Night)
	fountain_led_cyan = StandardMaterial3D.new()
	fountain_led_cyan.albedo_color = Color(0.24, 0.94, 1.0)
	fountain_led_cyan.emission_enabled = true
	fountain_led_cyan.emission = Color(0.14, 0.88, 1.0)
	fountain_led_cyan.emission_energy_multiplier = 0.9

	fountain_led_warm = StandardMaterial3D.new()
	fountain_led_warm.albedo_color = Color(1.0, 0.84, 0.54)
	fountain_led_warm.emission_enabled = true
	fountain_led_warm.emission = Color(1.0, 0.72, 0.34)
	fountain_led_warm.emission_energy_multiplier = 0.85

	# Queue stanchion braided rope / retractable belt
	stanchion_rope_mat = StandardMaterial3D.new()
	stanchion_rope_mat.albedo_color = Color(0.64, 0.12, 0.16)
	stanchion_rope_mat.roughness = 0.72

	# Burnished copper/bronze eddy-current magnetic brake fins (Apex Drop Tower)
	copper_brake_mat = StandardMaterial3D.new()
	copper_brake_mat.albedo_color = Color(0.76, 0.44, 0.24)
	copper_brake_mat.metallic = 0.88
	copper_brake_mat.roughness = 0.26


func set_night_factor(night_factor: float) -> void:
	## night_factor in [0.0 = bright day, 1.0 = deep night]
	var nf: float = clampf(night_factor, 0.0, 1.0)
	track_led_mat.emission_energy_multiplier = lerpf(0.55, 3.6, nf)
	warm_led_trim.emission_energy_multiplier = lerpf(0.45, 3.9, nf)
	lantern_glow_mat.emission_energy_multiplier = lerpf(0.50, 4.4, nf)
	station_light_mat.emission_energy_multiplier = lerpf(0.45, 3.2, nf)
	fountain_led_cyan.emission_energy_multiplier = lerpf(0.45, 4.6, nf)
	fountain_led_warm.emission_energy_multiplier = lerpf(0.40, 4.2, nf)
	fountain_water_mat.emission_energy_multiplier = lerpf(0.14, 1.05, nf)
