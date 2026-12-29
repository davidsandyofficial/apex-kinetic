class_name TerrainOcean
extends Node3D

## Builds "Solstice Ridge" — an alpine-coastal resort plateau overlooking a sunlit
## ocean cove with stratified coastal rock cliffs, animated reflective ocean water
## with shoreline foam, MultiMeshInstance3D multi-tiered coastal conifers with bark
## trunks, faceted jagged mossy coastal boulders, and a steel-and-timber entrance portal.

const TERRAIN_SIZE: float = 280.0
const TERRAIN_RES: int = 96
const PLATEAU_HEIGHT: float = 12.0

var mats: ProceduralMaterials
var ocean_mat: ShaderMaterial
var terrain_mesh_inst: MeshInstance3D
var ocean_mesh_inst: MeshInstance3D
var scenery_root: Node3D
var _lantern_positions: Array[Vector3] = []


func build(shared_mats: ProceduralMaterials) -> void:
	begin_build(shared_mats)
	build_step_terrain_and_ocean()
	build_step_pines_and_boulders()
	build_step_grass_shrubs_and_arch()


func begin_build(shared_mats: ProceduralMaterials) -> void:
	mats = shared_mats
	scenery_root = Node3D.new()
	scenery_root.name = "SceneryMultiMeshes"
	add_child(scenery_root)


func build_step_terrain_and_ocean() -> void:
	_build_terrain_mesh()
	_build_ocean_mesh()


func build_step_pines_and_boulders() -> void:
	_build_instanced_pines()
	_build_instanced_boulders()


func build_step_grass_shrubs_and_arch() -> void:
	_build_instanced_grass_tufts()
	_build_instanced_coastal_shrubs()
	_build_entrance_archway()


func get_terrain_height(x: float, z: float) -> float:
	## Deterministic analytical heightfield for Solstice Ridge:
	## - Flat resort plateau around x in [-62, 42], z in [-52, 34] at y = 12.0m
	## - Dramatic terraced coastal cliff dropping to ocean cove on +x / +z side
	## - Rolling alpine pine hills in the back (-z and -x)

	var cove_edge_x: float = 42.0 - 0.25 * z + sin(z * 0.065) * 6.5
	var cove_edge_z: float = 34.0 - 0.18 * x + cos(x * 0.055) * 5.5

	var dx_ocean: float = x - cove_edge_x
	var dz_ocean: float = z - cove_edge_z
	var ocean_dist: float = maxf(dx_ocean, dz_ocean)
	if dx_ocean > 0.0 and dz_ocean > 0.0:
		ocean_dist = Vector2(dx_ocean, dz_ocean).length()

	var h: float = PLATEAU_HEIGHT

	# Steep terraced cliff plunge into the sunlit ocean cove
	if ocean_dist > 0.0:
		var t: float = clampf(ocean_dist / 36.0, 0.0, 1.0)
		var smooth_drop: float = t * t * (3.0 - 2.0 * t)
		# Terraced coastal rock ledges + subtle natural crags along the cliff face
		var terrace: float = sin(smooth_drop * PI * 4.5) * 0.62 * (1.0 - t)
		var crag: float = (sin(x * 0.21 + z * 0.17) * cos(z * 0.24 - x * 0.13)) * 0.55 * sin(t * PI)
		h = lerpf(PLATEAU_HEIGHT, -6.5, smooth_drop) + terrace + crag

	# Alpine backdrop hills behind the park (-z and far -x)
	var back_z: float = maxf(0.0, -z - 52.0)
	var back_x: float = maxf(0.0, -x - 62.0)
	var ridge_d: float = Vector2(back_x, back_z).length()
	if ridge_d > 0.0:
		var ridge_t: float = clampf(ridge_d / 65.0, 0.0, 1.0)
		var hill: float = (sin(x * 0.045) * 0.5 + cos(z * 0.052) * 0.5 + 1.0) * 14.0 * ridge_t * ridge_t
		h += hill + ridge_t * 16.0

	# Subtle natural micro-undulation outside the flat central plaza
	var plaza_dist: float = Vector2(x + 8.0, z + 4.0).length()
	var flat_blend: float = smoothstep(28.0, 52.0, plaza_dist)
	var micro: float = (sin(x * 0.08) * cos(z * 0.09) + sin((x + z) * 0.05) * 0.5) * 0.65
	h += micro * flat_blend

	return h


func is_on_buildable_plateau(x: float, z: float) -> bool:
	var h: float = get_terrain_height(x, z)
	return h >= 9.5 and h <= 15.5 and absf(x) < 95.0 and absf(z) < 90.0


func _build_terrain_mesh() -> void:
	## Fast indexed ArrayMesh with analytical finite-difference normals (8x fewer vertices
	## and ~15x faster build than unindexed SurfaceTool + generate_normals).
	var half: float = TERRAIN_SIZE * 0.5
	var step: float = TERRAIN_SIZE / float(TERRAIN_RES)
	var stride: int = TERRAIN_RES + 1
	var vcount: int = stride * stride
	var inv_res: float = 1.0 / float(TERRAIN_RES)

	var heights := PackedFloat32Array()
	heights.resize(vcount)
	var verts := PackedVector3Array()
	verts.resize(vcount)
	var uvs := PackedVector2Array()
	uvs.resize(vcount)

	for iz in range(stride):
		var wz: float = -half + float(iz) * step
		var vz: float = float(iz) * inv_res
		var row_off: int = iz * stride
		for ix in range(stride):
			var wx: float = -half + float(ix) * step
			var hy: float = get_terrain_height(wx, wz)
			var idx: int = row_off + ix
			heights[idx] = hy
			verts[idx] = Vector3(wx, hy, wz)
			uvs[idx] = Vector2(float(ix) * inv_res, vz)

	var normals := PackedVector3Array()
	normals.resize(vcount)
	var two_step: float = step * 2.0
	for iz in range(stride):
		var izm: int = maxi(iz - 1, 0) * stride
		var izp: int = mini(iz + 1, TERRAIN_RES) * stride
		var iz0: int = iz * stride
		for ix in range(stride):
			var ixm: int = maxi(ix - 1, 0)
			var ixp: int = mini(ix + 1, TERRAIN_RES)
			var dhx: float = heights[iz0 + ixp] - heights[iz0 + ixm]
			var dhz: float = heights[izp + ix] - heights[izm + ix]
			normals[iz0 + ix] = Vector3(-dhx, two_step, -dhz).normalized()

	var indices := PackedInt32Array()
	indices.resize(TERRAIN_RES * TERRAIN_RES * 6)
	var k: int = 0
	for iz in range(TERRAIN_RES):
		var r0: int = iz * stride
		var r1: int = r0 + stride
		for ix in range(TERRAIN_RES):
			var i00: int = r0 + ix
			var i10: int = i00 + 1
			var i01: int = r1 + ix
			var i11: int = i01 + 1
			indices[k] = i00
			indices[k + 1] = i10
			indices[k + 2] = i01
			indices[k + 3] = i10
			indices[k + 4] = i11
			indices[k + 5] = i01
			k += 6

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var arr_mesh := ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var terrain_shader: Shader = load("res://assets/shaders/terrain_cliff.gdshader")
	var terrain_mat := ShaderMaterial.new()
	terrain_mat.shader = terrain_shader
	arr_mesh.surface_set_material(0, terrain_mat)

	terrain_mesh_inst = MeshInstance3D.new()
	terrain_mesh_inst.name = "SolsticeTerrain"
	terrain_mesh_inst.mesh = arr_mesh
	terrain_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(terrain_mesh_inst)


func _build_ocean_mesh() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(560.0, 560.0)
	plane.subdivide_width = 32
	plane.subdivide_depth = 32

	var water_shader: Shader = load("res://assets/shaders/ocean_water.gdshader")
	ocean_mat = ShaderMaterial.new()
	ocean_mat.shader = water_shader

	ocean_mesh_inst = MeshInstance3D.new()
	ocean_mesh_inst.name = "CoastalOcean"
	ocean_mesh_inst.mesh = plane
	ocean_mesh_inst.material_override = ocean_mat
	ocean_mesh_inst.position = Vector3(55.0, 0.0, 55.0)
	ocean_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ocean_mesh_inst)


func update_ocean_sky_tint(tint: Color) -> void:
	if ocean_mat != null:
		ocean_mat.set_shader_parameter("sky_tint", Vector3(tint.r, tint.g, tint.b))


func _build_instanced_pines() -> void:
	## Populates dense multi-tiered coastal conifers around the ridge perimeter and cliff shoulders
	## using 2 MultiMeshInstance3D nodes (textured bark trunks + sculpted multi-tier foliage).
	var rng := RandomNumberGenerator.new()
	rng.seed = 202604

	var tree_transforms: Array[Transform3D] = []
	for i in range(440):
		var tx: float = rng.randf_range(-128.0, 105.0)
		var tz: float = rng.randf_range(-125.0, 95.0)
		# Keep the central park buildable area and Valkyrie Arc corridor clear
		if tx > -48.0 and tx < 60.0 and tz > -42.0 and tz < 48.0:
			continue
		var ty: float = get_terrain_height(tx, tz)
		if ty < 4.5:
			continue
		var h_dx: float = get_terrain_height(tx + 2.0, tz)
		var h_dz: float = get_terrain_height(tx, tz + 2.0)
		if absf(h_dx - ty) > 2.4 or absf(h_dz - ty) > 2.4:
			continue
		var sc: float = rng.randf_range(0.78, 1.58)
		var rot_y: float = rng.randf_range(0.0, TAU)
		var lean_x: float = rng.randf_range(-0.04, 0.04)
		var lean_z: float = rng.randf_range(-0.04, 0.04)
		var basis := Basis.from_euler(Vector3(lean_x, rot_y, lean_z)).scaled(Vector3(sc, sc * rng.randf_range(0.92, 1.28), sc))
		tree_transforms.append(Transform3D(basis, Vector3(tx, ty - 0.35, tz)))

	# Tapered textured-bark trunk mesh
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.13
	trunk_mesh.bottom_radius = 0.38
	trunk_mesh.height = 4.4
	trunk_mesh.radial_segments = 8
	trunk_mesh.material = mats.bark_mat

	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.mesh = trunk_mesh
	trunk_mm.instance_count = tree_transforms.size()

	# Rich multi-tiered sculpted coastal conifer canopy mesh
	var canopy_mesh: ArrayMesh = make_coastal_conifer_mesh()
	var canopy_mm := MultiMesh.new()
	canopy_mm.transform_format = MultiMesh.TRANSFORM_3D
	canopy_mm.use_colors = true
	canopy_mm.mesh = canopy_mesh
	canopy_mm.instance_count = tree_transforms.size()

	var evergreen_palette: Array[Color] = [
		Color(0.09, 0.22, 0.12), # Deep Pacific Douglas fir
		Color(0.11, 0.26, 0.16), # Coastal Sitka spruce
		Color(0.08, 0.19, 0.14), # Dark blue-spruce shadow
		Color(0.14, 0.28, 0.13), # Sunlit alpine cedar
		Color(0.10, 0.23, 0.11), # Classic pine evergreen
	]

	for i in range(tree_transforms.size()):
		var xf: Transform3D = tree_transforms[i]
		var trunk_xf := xf
		trunk_xf.origin += Vector3(0.0, 2.0 * xf.basis.get_scale().y, 0.0)
		trunk_mm.set_instance_transform(i, trunk_xf)
		canopy_mm.set_instance_transform(i, xf)
		var base_c: Color = evergreen_palette[rng.randi() % evergreen_palette.size()]
		var v_mul: float = rng.randf_range(0.84, 1.18)
		canopy_mm.set_instance_color(i, Color(base_c.r * v_mul, base_c.g * v_mul, base_c.b * v_mul))

	var trunk_inst := MultiMeshInstance3D.new()
	trunk_inst.name = "PineTrunks"
	trunk_inst.multimesh = trunk_mm
	trunk_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	scenery_root.add_child(trunk_inst)

	var canopy_inst := MultiMeshInstance3D.new()
	canopy_inst.name = "PineCanopies"
	canopy_inst.multimesh = canopy_mm
	canopy_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	scenery_root.add_child(canopy_inst)


static func make_coastal_conifer_mesh() -> ArrayMesh:
	## Builds a rich 6-tier sculpted coastal conifer canopy with jagged drooping bough
	## tips, organic tier rotation, closed dark undersides, and vertical AO shading.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var tiers: Array = [
		{"y_bot": 1.65, "y_mid": 2.45, "y_top": 4.4, "r_out": 2.55, "r_in": 1.68, "twist": 0.0, "tint": 0.72},
		{"y_bot": 2.95, "y_mid": 3.65, "y_top": 5.6, "r_out": 2.22, "r_in": 1.46, "twist": 0.42, "tint": 0.80},
		{"y_bot": 4.25, "y_mid": 4.90, "y_top": 6.8, "r_out": 1.88, "r_in": 1.22, "twist": 0.88, "tint": 0.88},
		{"y_bot": 5.55, "y_mid": 6.10, "y_top": 7.9, "r_out": 1.48, "r_in": 0.96, "twist": 1.35, "tint": 0.95},
		{"y_bot": 6.80, "y_mid": 7.25, "y_top": 9.0, "r_out": 1.06, "r_in": 0.68, "twist": 1.92, "tint": 1.02},
		{"y_bot": 7.95, "y_mid": 8.30, "y_top": 10.1, "r_out": 0.62, "r_in": 0.40, "twist": 2.40, "tint": 1.08},
	]
	var segs: int = 12
	for t_idx in range(tiers.size()):
		var tier: Dictionary = tiers[t_idx]
		var y_bot: float = float(tier["y_bot"])
		var y_mid: float = float(tier["y_mid"])
		var y_top: float = float(tier["y_top"])
		var r_out: float = float(tier["r_out"])
		var r_in: float = float(tier["r_in"])
		var twist: float = float(tier["twist"])
		var tint: float = float(tier["tint"])

		var apex := Vector3(0.0, y_top, 0.0)
		var hub_bot := Vector3(0.0, y_mid + 0.15, 0.0)
		var c_top := Color(tint * 1.08, tint * 1.12, tint * 1.04)
		var c_tip := Color(tint * 0.96, tint * 1.02, tint * 0.92)
		var c_in := Color(tint * 0.62, tint * 0.68, tint * 0.64)
		var c_under := Color(tint * 0.44, tint * 0.48, tint * 0.46)

		var ring_pts: Array[Vector3] = []
		var ring_cols: Array[Color] = []
		for s in range(segs):
			var ang: float = float(s) / float(segs) * TAU + twist
			var is_tip: bool = (s % 2 == 0)
			var jitter: float = 1.0 + sin(float(s * 5 + t_idx * 13)) * 0.11
			var rad: float = (r_out if is_tip else r_in) * jitter
			# Droop outer bough tips down naturally
			var y_pt: float = (y_bot - 0.18 * jitter) if is_tip else y_mid
			ring_pts.append(Vector3(cos(ang) * rad, y_pt, sin(ang) * rad))
			ring_cols.append(c_tip if is_tip else c_in)

		for s in range(segs):
			var n: int = (s + 1) % segs
			var p0: Vector3 = ring_pts[s]
			var p1: Vector3 = ring_pts[n]
			var col0: Color = ring_cols[s]
			var col1: Color = ring_cols[n]

			# Upper bough facet
			st.set_color(c_top)
			st.add_vertex(apex)
			st.set_color(col1)
			st.add_vertex(p1)
			st.set_color(col0)
			st.add_vertex(p0)

			# Closed shadowed underside facet so trees look full from POV below
			st.set_color(c_under)
			st.add_vertex(hub_bot)
			st.set_color(col0.darkened(0.35))
			st.add_vertex(p0)
			st.set_color(col1.darkened(0.35))
			st.add_vertex(p1)

	st.generate_normals()
	var m: ArrayMesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.86
	mat.metallic = 0.0
	m.surface_set_material(0, mat)
	return m


func _build_instanced_boulders() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 88421
	var boulder_xfs: Array[Transform3D] = []

	for i in range(155):
		var bx: float = rng.randf_range(-90.0, 118.0)
		var bz: float = rng.randf_range(-85.0, 112.0)
		var by: float = get_terrain_height(bx, bz)
		# Place boulders along the rocky shoreline, cliff terraces, and outer meadows
		if by < -1.8 or (by > 10.8 and absf(bx) < 42.0 and absf(bz) < 34.0):
			continue
		var sx: float = rng.randf_range(1.2, 4.4)
		var sy: float = rng.randf_range(0.85, 2.9)
		var sz: float = rng.randf_range(1.2, 4.0)
		var basis := Basis.from_euler(Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(0.0, TAU), rng.randf_range(-0.35, 0.35))).scaled(Vector3(sx, sy, sz))
		boulder_xfs.append(Transform3D(basis, Vector3(bx, by - 0.42, bz)))

	var rock_mesh: ArrayMesh = _make_jagged_boulder_mesh()

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = rock_mesh
	mm.instance_count = boulder_xfs.size()
	for i in range(boulder_xfs.size()):
		mm.set_instance_transform(i, boulder_xfs[i])

	var inst := MultiMeshInstance3D.new()
	inst.name = "CoastalBoulders"
	inst.multimesh = mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	scenery_root.add_child(inst)


func _make_jagged_boulder_mesh() -> ArrayMesh:
	## Builds a flat-shaded faceted jagged coastal granite rock mesh from a subdivided
	## icosahedron with deterministic angular ridge displacement and mossy top faces.
	var phi: float = (1.0 + sqrt(5.0)) * 0.5
	var base_verts: Array[Vector3] = [
		Vector3(-1, phi, 0), Vector3(1, phi, 0), Vector3(-1, -phi, 0), Vector3(1, -phi, 0),
		Vector3(0, -1, phi), Vector3(0, 1, phi), Vector3(0, -1, -phi), Vector3(0, 1, -phi),
		Vector3(phi, 0, -1), Vector3(phi, 0, 1), Vector3(-phi, 0, -1), Vector3(-phi, 0, 1),
	]
	for i in range(base_verts.size()):
		base_verts[i] = base_verts[i].normalized()

	var tris: Array[Vector3i] = [
		Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10), Vector3i(0, 10, 11),
		Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2), Vector3i(10, 7, 6), Vector3i(7, 1, 8),
		Vector3i(3, 9, 4), Vector3i(3, 4, 2), Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9),
		Vector3i(4, 9, 5), Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1),
	]

	# One subdivision pass -> 80 crisp angular facets
	var sub_tris: Array[Array] = []
	for t in tris:
		var a: Vector3 = base_verts[t.x]
		var b: Vector3 = base_verts[t.y]
		var c: Vector3 = base_verts[t.z]
		var ab: Vector3 = (a + b).normalized()
		var bc: Vector3 = (b + c).normalized()
		var ca: Vector3 = (c + a).normalized()
		sub_tris.append([a, ab, ca])
		sub_tris.append([b, bc, ab])
		sub_tris.append([c, ca, bc])
		sub_tris.append([ab, bc, ca])

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for tri in sub_tris:
		var p0: Vector3 = _displace_rock_vertex(tri[0])
		var p1: Vector3 = _displace_rock_vertex(tri[1])
		var p2: Vector3 = _displace_rock_vertex(tri[2])
		var face_n: Vector3 = (p1 - p0).cross(p2 - p0).normalized()
		var moss_blend: float = smoothstep(0.45, 0.85, face_n.y)
		var base_rock := Color(0.28, 0.29, 0.30).lerp(Color(0.38, 0.36, 0.33), clampf(p0.y * 0.5 + 0.5, 0.0, 1.0))
		var mossy_top := Color(0.21, 0.29, 0.16)
		var fcol: Color = base_rock.lerp(mossy_top, moss_blend * 0.62)

		# Flat-shaded unique vertices per triangle for crisp chiseled rock planes
		st.set_normal(face_n)
		st.set_color(fcol)
		st.add_vertex(p0)
		st.set_normal(face_n)
		st.set_color(fcol)
		st.add_vertex(p1)
		st.set_normal(face_n)
		st.set_color(fcol)
		st.add_vertex(p2)

	var m: ArrayMesh = st.commit()
	m.surface_set_material(0, mats.rock_boulder_mat)
	return m


func _displace_rock_vertex(dir: Vector3) -> Vector3:
	# Deterministic faceted rock cleavage planes
	var ridge1: float = absf(sin(dir.x * 3.1 + dir.z * 2.4)) * 0.24
	var ridge2: float = absf(cos(dir.y * 2.8 - dir.x * 2.1)) * 0.18
	var flat_cut: float = maxf(0.0, dir.y) * 0.16
	var r: float = 0.86 + ridge1 + ridge2 - flat_cut
	return Vector3(dir.x * r, dir.y * r * 0.78, dir.z * r)


func _is_in_paved_or_station_zone(x: float, z: float) -> bool:
	## Keeps wild grass tufts and coastal shrubs off starter cobblestone walkways,
	## central plaza pavers, Valkyrie Arc station pad, Bistro Terrace, Gyro Pendulum,
	## and entrance portal apron.
	# Main entrance archway & promenade spine (gx in [-9, 3], gz in [-1, 1])
	if x >= -41.5 and x <= 16.5 and z >= -7.8 and z <= 7.8:
		return true
	# North walkway branch & Valkyrie Arc station pad (station around x in [-22, -2], z = -14)
	if x >= -26.5 and x <= 2.5 and z >= -19.5 and z <= -6.0:
		return true
	# South walkway branch, Bistro Terrace (-12, 14) & Gyro Pendulum (14, 14)
	if x >= -19.5 and x <= 22.0 and z >= 6.0 and z <= 22.5:
		return true
	return false


func _build_instanced_grass_tufts() -> void:
	## Scatters wild coastal fescue/sedge grass tufts naturally across flatter plateau
	## slopes using a single shadowless MultiMeshInstance3D (WebGL2 friendly).
	var rng := RandomNumberGenerator.new()
	rng.seed = 551903

	var tuft_xfs: Array[Transform3D] = []
	var tuft_cols: Array[Color] = []

	var grass_palette: Array[Color] = [
		Color(0.24, 0.37, 0.15), # Coastal meadow green
		Color(0.20, 0.33, 0.14), # Deep alpine turf
		Color(0.32, 0.40, 0.18), # Sunlit fescue olive
		Color(0.38, 0.39, 0.20), # Warm golden-tipped coastal sedge
		Color(0.18, 0.31, 0.16), # Shaded sage grass
	]

	for _i in range(950):
		var gx: float = rng.randf_range(-88.0, 56.0)
		var gz: float = rng.randf_range(-82.0, 52.0)
		if _is_in_paved_or_station_zone(gx, gz):
			continue
		var gy: float = get_terrain_height(gx, gz)
		# Only on plateau & gentle meadow hills, safely above cliffs & ocean
		if gy < 10.6 or gy > 22.5:
			continue
		# Slope check: avoid steep cliff edges
		var hx: float = get_terrain_height(gx + 1.5, gz)
		var hz: float = get_terrain_height(gx, gz + 1.5)
		if absf(hx - gy) > 0.65 or absf(hz - gy) > 0.65:
			continue

		# Natural clumping bias via trigonometric meadow density field
		var cluster: float = sin(gx * 0.11 + gz * 0.08) * cos(gz * 0.13 - gx * 0.06)
		if cluster < -0.35 and rng.randf() < 0.65:
			continue

		var sc_xz: float = rng.randf_range(0.75, 1.55)
		var sc_y: float = rng.randf_range(0.68, 1.45)
		var rot_y: float = rng.randf_range(0.0, TAU)
		var tilt_x: float = rng.randf_range(-0.10, 0.10)
		var tilt_z: float = rng.randf_range(-0.10, 0.10)
		var basis := Basis.from_euler(Vector3(tilt_x, rot_y, tilt_z)).scaled(Vector3(sc_xz, sc_y, sc_xz))
		tuft_xfs.append(Transform3D(basis, Vector3(gx, gy - 0.04, gz)))

		var base_c: Color = grass_palette[rng.randi() % grass_palette.size()]
		var v_mul: float = rng.randf_range(0.86, 1.15)
		tuft_cols.append(Color(base_c.r * v_mul, base_c.g * v_mul, base_c.b * v_mul))
		if tuft_xfs.size() >= 480:
			break

	var tuft_mesh: ArrayMesh = _make_grass_tuft_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = tuft_mesh
	mm.instance_count = tuft_xfs.size()
	for i in range(tuft_xfs.size()):
		mm.set_instance_transform(i, tuft_xfs[i])
		mm.set_instance_color(i, tuft_cols[i])

	var inst := MultiMeshInstance3D.new()
	inst.name = "WildCoastalGrassTufts"
	inst.multimesh = mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scenery_root.add_child(inst)


func _make_grass_tuft_mesh() -> ArrayMesh:
	## Builds a crisp 7-blade splayed wild coastal grass tuft with curved tapered blades
	## and grounded dark-root to sunlit-tip vertex shading.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var c_root := Color(0.50, 0.54, 0.44)
	var c_mid := Color(0.86, 0.90, 0.78)
	var c_tip := Color(1.12, 1.10, 0.88)

	var blade_count: int = 7
	for b in range(blade_count):
		var ang: float = (float(b) / float(blade_count)) * TAU + sin(float(b) * 2.3) * 0.25
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var base_off: Vector3 = dir * (0.04 + float(b % 3) * 0.035)
		var h: float = 0.36 + float((b * 17) % 5) * 0.055
		var lean: float = 0.14 + float((b * 13) % 4) * 0.045
		var half_w: float = 0.052

		var b_l: Vector3 = base_off - side * half_w
		var b_r: Vector3 = base_off + side * half_w
		var m_l: Vector3 = base_off + dir * (lean * 0.45) + Vector3(0.0, h * 0.56, 0.0) - side * (half_w * 0.62)
		var m_r: Vector3 = base_off + dir * (lean * 0.45) + Vector3(0.0, h * 0.56, 0.0) + side * (half_w * 0.62)
		var tip: Vector3 = base_off + dir * lean + Vector3(0.0, h, 0.0)

		# Lower blade quad (2 triangles)
		st.set_color(c_root)
		st.add_vertex(b_l)
		st.set_color(c_root)
		st.add_vertex(b_r)
		st.set_color(c_mid)
		st.add_vertex(m_r)

		st.set_color(c_root)
		st.add_vertex(b_l)
		st.set_color(c_mid)
		st.add_vertex(m_r)
		st.set_color(c_mid)
		st.add_vertex(m_l)

		# Upper tapered blade tip
		st.set_color(c_mid)
		st.add_vertex(m_l)
		st.set_color(c_mid)
		st.add_vertex(m_r)
		st.set_color(c_tip)
		st.add_vertex(tip)

	st.generate_normals()
	var m: ArrayMesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.86
	mat.metallic = 0.0
	m.surface_set_material(0, mat)
	return m


func _build_instanced_coastal_shrubs() -> void:
	## Scatters low sculpted coastal sage & juniper shrubs across flatter plateau
	## margins and cliff-shoulder meadows in a single MultiMeshInstance3D.
	var rng := RandomNumberGenerator.new()
	rng.seed = 773412

	var shrub_xfs: Array[Transform3D] = []
	var shrub_cols: Array[Color] = []

	var shrub_palette: Array[Color] = [
		Color(0.14, 0.28, 0.14), # Coastal juniper
		Color(0.19, 0.31, 0.17), # Pacific sagebrush
		Color(0.16, 0.26, 0.12), # Deep evergreen heather
		Color(0.23, 0.32, 0.16), # Sunlit coastal salal
		Color(0.13, 0.24, 0.15), # Shaded alpine shrub
	]

	for _i in range(420):
		var sx: float = rng.randf_range(-92.0, 56.0)
		var sz: float = rng.randf_range(-84.0, 52.0)
		if _is_in_paved_or_station_zone(sx, sz):
			continue
		var sy: float = get_terrain_height(sx, sz)
		if sy < 10.2 or sy > 24.0:
			continue
		var hx: float = get_terrain_height(sx + 1.8, sz)
		var hz: float = get_terrain_height(sx, sz + 1.8)
		if absf(hx - sy) > 0.95 or absf(hz - sy) > 0.95:
			continue

		var sc_xz: float = rng.randf_range(0.68, 1.42)
		var sc_y: float = rng.randf_range(0.62, 1.24)
		var rot_y: float = rng.randf_range(0.0, TAU)
		var basis := Basis.from_euler(Vector3(rng.randf_range(-0.08, 0.08), rot_y, rng.randf_range(-0.08, 0.08))).scaled(Vector3(sc_xz, sc_y, sc_xz))
		shrub_xfs.append(Transform3D(basis, Vector3(sx, sy - 0.12, sz)))

		var base_c: Color = shrub_palette[rng.randi() % shrub_palette.size()]
		var v_mul: float = rng.randf_range(0.85, 1.16)
		shrub_cols.append(Color(base_c.r * v_mul, base_c.g * v_mul, base_c.b * v_mul))
		if shrub_xfs.size() >= 135:
			break

	var shrub_mesh: ArrayMesh = _make_coastal_shrub_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = shrub_mesh
	mm.instance_count = shrub_xfs.size()
	for i in range(shrub_xfs.size()):
		mm.set_instance_transform(i, shrub_xfs[i])
		mm.set_instance_color(i, shrub_cols[i])

	var inst := MultiMeshInstance3D.new()
	inst.name = "CoastalShrubs"
	inst.multimesh = mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	scenery_root.add_child(inst)


func _make_coastal_shrub_mesh() -> ArrayMesh:
	## Builds a sculpted multi-lobe low coastal shrub with faceted organic foliage
	## clusters and vertical ambient-occlusion vertex shading.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var lobes: Array = [
		{"c": Vector3(0.0, 0.42, 0.0), "rx": 0.64, "ry": 0.46, "rz": 0.58},
		{"c": Vector3(0.38, 0.30, 0.22), "rx": 0.48, "ry": 0.36, "rz": 0.46},
		{"c": Vector3(-0.36, 0.28, 0.26), "rx": 0.46, "ry": 0.34, "rz": 0.44},
		{"c": Vector3(0.06, 0.30, -0.38), "rx": 0.50, "ry": 0.35, "rz": 0.45},
	]

	var segs: int = 8
	for l_idx in range(lobes.size()):
		var lobe: Dictionary = lobes[l_idx]
		var center: Vector3 = lobe["c"]
		var rx: float = float(lobe["rx"])
		var ry: float = float(lobe["ry"])
		var rz: float = float(lobe["rz"])

		var top_v: Vector3 = center + Vector3(0.0, ry, 0.0)
		var bot_v: Vector3 = center + Vector3(0.0, -ry * 0.65, 0.0)
		var c_top := Color(1.08, 1.12, 1.00)
		var c_mid_a := Color(0.86, 0.92, 0.80)
		var c_mid_b := Color(0.68, 0.74, 0.66)
		var c_bot := Color(0.38, 0.42, 0.38)

		var ring: Array[Vector3] = []
		var rcols: Array[Color] = []
		for s in range(segs):
			var a: float = float(s) / float(segs) * TAU + float(l_idx) * 0.5
			var jit: float = 0.88 + 0.24 * absf(sin(float(s * 3 + l_idx * 7)))
			var pt: Vector3 = center + Vector3(cos(a) * rx * jit, sin(float(s * 2 + l_idx)) * 0.06, sin(a) * rz * jit)
			ring.append(pt)
			rcols.append(c_mid_a if (s % 2 == 0) else c_mid_b)

		for s in range(segs):
			var n: int = (s + 1) % segs
			# Upper dome facet
			st.set_color(c_top)
			st.add_vertex(top_v)
			st.set_color(rcols[n])
			st.add_vertex(ring[n])
			st.set_color(rcols[s])
			st.add_vertex(ring[s])
			# Lower underside facet
			st.set_color(c_bot)
			st.add_vertex(bot_v)
			st.set_color(rcols[s].darkened(0.28))
			st.add_vertex(ring[s])
			st.set_color(rcols[n].darkened(0.28))
			st.add_vertex(ring[n])

	st.generate_normals()
	var m: ArrayMesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	mat.metallic = 0.0
	m.surface_set_material(0, mat)
	return m


func _build_entrance_archway() -> void:
	## Sleek alpine-coastal dark steel, slatted cedar timber, and glass park entrance portal.
	var arch := Node3D.new()
	arch.name = "ParkEntranceArch"
	var base_y: float = get_terrain_height(-36.0, 0.0)
	arch.position = Vector3(-36.0, base_y, 0.0)
	add_child(arch)

	# Concrete foundation pads & twin dark anthracite steel columns
	for side in [-1.0, 1.0]:
		var pad := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(2.2, 1.0, 2.2)
		pad.mesh = pbox
		pad.material_override = mats.concrete_footer
		pad.position = Vector3(0.0, 0.0, side * 5.4)
		arch.add_child(pad)

		var pillar := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.15, 7.2, 1.35)
		pillar.mesh = box
		pillar.material_override = mats.arch_dark_steel
		pillar.position = Vector3(0.0, 3.6, side * 5.4)
		arch.add_child(pillar)

		var accent := MeshInstance3D.new()
		var abox := BoxMesh.new()
		abox.size = Vector3(1.22, 6.6, 0.14)
		accent.mesh = abox
		accent.material_override = mats.warm_led_trim
		accent.position = Vector3(0.0, 3.6, side * 4.68)
		arch.add_child(accent)

	# Cantilevered dark steel roof fascia + warm slatted timber soffit + tinted glass skylight
	var canopy := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(4.0, 0.42, 13.8)
	canopy.mesh = cbox
	canopy.material_override = mats.arch_dark_steel
	canopy.position = Vector3(0.0, 7.32, 0.0)
	arch.add_child(canopy)

	var soffit := MeshInstance3D.new()
	var sbox := BoxMesh.new()
	sbox.size = Vector3(3.6, 0.16, 13.2)
	soffit.mesh = sbox
	soffit.material_override = mats.arch_slatted_timber
	soffit.position = Vector3(0.0, 7.04, 0.0)
	arch.add_child(soffit)

	var glass_roof := MeshInstance3D.new()
	var gbox := BoxMesh.new()
	gbox.size = Vector3(5.6, 0.14, 10.6)
	glass_roof.mesh = gbox
	glass_roof.material_override = mats.arch_glass
	glass_roof.position = Vector3(0.0, 7.56, 0.0)
	arch.add_child(glass_roof)

	# Warm glowing LED eave trim along front & back of entrance canopy
	for fx in [-1.0, 1.0]:
		var eave := MeshInstance3D.new()
		var ebox := BoxMesh.new()
		ebox.size = Vector3(0.10, 0.09, 13.7)
		eave.mesh = ebox
		eave.material_override = mats.warm_led_trim
		eave.position = Vector3(fx * 2.02, 7.14, 0.0)
		arch.add_child(eave)

	# Minimalist backlit entrance signage
	var sign_lbl := Label3D.new()
	sign_lbl.text = "SOLSTICE RIDGE"
	sign_lbl.font_size = 64
	sign_lbl.outline_size = 10
	sign_lbl.modulate = Color(1.0, 0.93, 0.78)
	sign_lbl.position = Vector3(2.08, 7.36, 0.0)
	sign_lbl.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	arch.add_child(sign_lbl)
