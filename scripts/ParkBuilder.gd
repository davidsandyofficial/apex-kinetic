class_name ParkBuilder
extends Node3D

## Modular Park Builder & Attraction Simulator:
## - Paths & Plazas (4m grid snapped, textured cobblestone & slate pavers with leveled pads & stone curbs)
## - Thrill Flat Rides: sculpted "Gyro Pendulum" & "Apex Drop Tower" (animated cycles)
## - Alpine-Coastal Steel-and-Glass Pavilions: "Bistro Terrace" & "Kinetic Merch & Restrooms"
## - Scenery & Lighting Props (Multi-Tiered Coastal Pine Grove, Architectural Plaza Lamp, Kinetic Sculpture)
## - Populates the starter Hero Showcase entrance plaza, walkways, flat ride, and cafe on frame 1.

signal structure_placed(kind: String, name: String, cost: float)
signal attraction_selected(attraction: Dictionary)

const TOOL_NONE: String = ""
const TOOL_PATH_COBBLE: String = "path_cobble"
const TOOL_PATH_PLAZA: String = "path_plaza"
const TOOL_GYRO_PENDULUM: String = "gyro_pendulum"
const TOOL_DROP_TOWER: String = "drop_tower"
const TOOL_BISTRO: String = "bistro_terrace"
const TOOL_MERCH: String = "kinetic_merch"
const TOOL_PINE_GROVE: String = "pine_grove"
const TOOL_LANTERN: String = "plaza_lantern"
const TOOL_SCULPTURE: String = "kinetic_sculpture"

const TOOL_COSTS: Dictionary = {
	TOOL_PATH_COBBLE: 45.0,
	TOOL_PATH_PLAZA: 65.0,
	TOOL_GYRO_PENDULUM: 6500.0,
	TOOL_DROP_TOWER: 8200.0,
	TOOL_BISTRO: 2800.0,
	TOOL_MERCH: 2400.0,
	TOOL_PINE_GROVE: 350.0,
	TOOL_LANTERN: 180.0,
	TOOL_SCULPTURE: 950.0,
}

var active_tool: String = TOOL_NONE
var path_cells: Dictionary = {} # Vector2i -> Vector3 world pos
var path_cell_kinds: Dictionary = {} # Vector2i -> String tool kind
var path_points: Array[Vector3] = []
var attractions: Array[Dictionary] = []
var pavilions: Array[Dictionary] = []
var placed_props: Array[Dictionary] = []
var scenic_score: float = 0.0

var _mats: ProceduralMaterials
var _terrain: TerrainOcean
var _paths_root: Node3D
var _curbs_root: Node3D
var _rides_root: Node3D
var _props_root: Node3D
var _ghost_node: MeshInstance3D
var _next_attr_id: int = 100
var _shared_conifer_mesh: ArrayMesh
var _path_pad_mesh: BoxMesh
var _path_tile_mesh: BoxMesh
var _fountain_jets: Array[Node3D] = []
var _fountain_lights: Array[OmniLight3D] = []
var _fountain_time: float = 0.0


func setup(shared_mats: ProceduralMaterials, terrain: TerrainOcean) -> void:
	_mats = shared_mats
	_terrain = terrain
	_shared_conifer_mesh = TerrainOcean.make_coastal_conifer_mesh()
	_path_pad_mesh = BoxMesh.new()
	_path_pad_mesh.size = Vector3(4.06, 0.96, 4.06)
	_path_tile_mesh = BoxMesh.new()
	_path_tile_mesh.size = Vector3(4.02, 0.14, 4.02)

	_paths_root = Node3D.new()
	_paths_root.name = "PathsAndPlazas"
	add_child(_paths_root)

	_curbs_root = Node3D.new()
	_curbs_root.name = "StoneCurbs"
	add_child(_curbs_root)

	_rides_root = Node3D.new()
	_rides_root.name = "FlatRidesAndPavilions"
	add_child(_rides_root)

	_props_root = Node3D.new()
	_props_root.name = "ParkSceneryProps"
	add_child(_props_root)

	_ghost_node = MeshInstance3D.new()
	_ghost_node.name = "ParkBuilderGhost"
	_ghost_node.visible = false
	_ghost_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost_node)

	_build_starter_plaza_showcase()


func _build_starter_plaza_showcase() -> void:
	## Frame-1 Hero Showcase: entrance promenade, modern stone water fountain, Valkyrie Arc plaza,
	## Gyro Pendulum flat ride, Bistro Terrace food pavilion, benches, hedges & warm streetlamps.
	for gx in range(-9, 4):
		for gz in range(-1, 2):
			place_path_cell(Vector2i(gx, gz), TOOL_PATH_PLAZA if abs(gz) <= 1 and gx >= -4 and gx <= 0 else TOOL_PATH_COBBLE, true, false)

	# Branch north to Valkyrie Arc station (x=-12, z=-14)
	for gz in range(-4, -1):
		place_path_cell(Vector2i(-3, gz), TOOL_PATH_COBBLE, true, false)
		place_path_cell(Vector2i(-2, gz), TOOL_PATH_COBBLE, true, false)

	# Branch south to Gyro Pendulum & Bistro Terrace
	for gz in range(2, 6):
		place_path_cell(Vector2i(-2, gz), TOOL_PATH_COBBLE, true, false)
		place_path_cell(Vector2i(-1, gz), TOOL_PATH_COBBLE, true, false)
		place_path_cell(Vector2i(2, gz), TOOL_PATH_COBBLE, true, false)

	_rebuild_perimeter_curbs()

	# Place starter Thrill Flat Ride ("Gyro Pendulum") & Food Pavilion ("Bistro Terrace")
	_spawn_gyro_pendulum(Vector3(14.0, _terrain.get_terrain_height(14.0, 14.0), 14.0))
	_spawn_bistro_terrace(Vector3(-12.0, _terrain.get_terrain_height(-12.0, 14.0), 14.0))

	# Place warm-glowing architectural plaza streetlamps along the promenade
	var lamp_coords: Array[Vector2] = [
		Vector2(-26.0, -5.8), Vector2(-26.0, 5.8),
		Vector2(-14.0, -5.8), Vector2(-14.0, 5.8),
		Vector2(-2.0, -5.8), Vector2(-2.0, 5.8),
		Vector2(10.0, -5.8), Vector2(10.0, 5.8),
		Vector2(-6.0, 16.0), Vector2(6.0, 16.0),
	]
	for lc in lamp_coords:
		_spawn_streetlamp(Vector3(lc.x, _terrain.get_terrain_height(lc.x, lc.y), lc.y))

	# Centerpiece Modern Stone Water Fountain in the heart of the main promenade
	_spawn_promenade_fountain(Vector3(-8.0, _terrain.get_terrain_height(-8.0, 0.0), 0.0))
	# Kinetic Sculpture welcoming guests near the western promenade approach
	_spawn_sculpture(Vector3(-22.0, _terrain.get_terrain_height(-22.0, 0.0), 0.0))
	_build_starter_benches_and_hedges()


func _build_starter_benches_and_hedges() -> void:
	var bench_mesh := BoxMesh.new()
	bench_mesh.size = Vector3(1.85, 0.52, 0.62)
	bench_mesh.material = _mats.arch_timber

	var hedge_mesh := BoxMesh.new()
	hedge_mesh.size = Vector3(2.2, 0.92, 0.88)
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.14, 0.32, 0.15)
	hmat.roughness = 0.86
	hedge_mesh.material = hmat

	var b_pts: Array[Vector2] = [
		Vector2(-20.0, -5.2), Vector2(-20.0, 5.2),
		Vector2(-4.0, 5.2), Vector2(4.0, -5.2),
		Vector2(-8.0, 11.0), Vector2(4.0, 12.0),
	]
	var b_mm := MultiMesh.new()
	b_mm.transform_format = MultiMesh.TRANSFORM_3D
	b_mm.mesh = bench_mesh
	b_mm.instance_count = b_pts.size()
	for i in range(b_pts.size()):
		var p: Vector2 = b_pts[i]
		var y: float = _terrain.get_terrain_height(p.x, p.y)
		b_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(p.x, y + 0.34, p.y)))
	var b_inst := MultiMeshInstance3D.new()
	b_inst.name = "PlazaBenches"
	b_inst.multimesh = b_mm
	_props_root.add_child(b_inst)

	var h_pts: Array[Vector2] = [
		Vector2(-29.0, -6.2), Vector2(-29.0, 6.2),
		Vector2(-17.0, -6.2), Vector2(-17.0, 6.2),
		Vector2(2.0, -6.2), Vector2(8.0, 6.2),
		Vector2(-16.0, 14.0), Vector2(-4.0, 19.0),
	]
	var h_mm := MultiMesh.new()
	h_mm.transform_format = MultiMesh.TRANSFORM_3D
	h_mm.mesh = hedge_mesh
	h_mm.instance_count = h_pts.size()
	for i in range(h_pts.size()):
		var p: Vector2 = h_pts[i]
		var y: float = _terrain.get_terrain_height(p.x, p.y)
		h_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(p.x, y + 0.45, p.y)))
	var h_inst := MultiMeshInstance3D.new()
	h_inst.name = "OrnamentalHedges"
	h_inst.multimesh = h_mm
	_props_root.add_child(h_inst)
	scenic_score += 24.0


func set_tool(tool_id: String) -> void:
	active_tool = tool_id
	_ghost_node.visible = (tool_id != TOOL_NONE)
	if tool_id == TOOL_NONE:
		return
	var box := BoxMesh.new()
	match tool_id:
		TOOL_PATH_COBBLE, TOOL_PATH_PLAZA:
			box.size = Vector3(4.0, 0.28, 4.0)
		TOOL_GYRO_PENDULUM:
			box.size = Vector3(11.0, 14.0, 11.0)
		TOOL_DROP_TOWER:
			box.size = Vector3(8.5, 32.0, 8.5)
		TOOL_BISTRO, TOOL_MERCH:
			box.size = Vector3(9.4, 4.6, 7.8)
		TOOL_PINE_GROVE:
			box.size = Vector3(5.5, 8.0, 5.5)
		TOOL_LANTERN:
			box.size = Vector3(1.0, 4.5, 1.0)
		TOOL_SCULPTURE:
			box.size = Vector3(3.5, 4.5, 3.5)
		_:
			box.size = Vector3(4.0, 2.0, 4.0)
	_ghost_node.mesh = box


func update_ghost(world_pos: Vector3) -> void:
	if active_tool == TOOL_NONE:
		_ghost_node.visible = false
		return
	var snapped := Vector3(roundf(world_pos.x / 4.0) * 4.0, 0.0, roundf(world_pos.z / 4.0) * 4.0)
	var gy: float = _terrain.get_terrain_height(snapped.x, snapped.z)
	var valid: bool = _terrain.is_on_buildable_plateau(snapped.x, snapped.z)
	var half_h: float = 0.2
	if _ghost_node.mesh is BoxMesh:
		half_h = (_ghost_node.mesh as BoxMesh).size.y * 0.5
	_ghost_node.position = Vector3(snapped.x, gy + half_h, snapped.z)
	_ghost_node.material_override = _mats.ghost_valid_mat if valid else _mats.ghost_invalid_mat
	_ghost_node.visible = true


func try_place_at(world_pos: Vector3, available_cash: float) -> Dictionary:
	if active_tool == TOOL_NONE:
		return {"ok": false}
	var snapped := Vector3(roundf(world_pos.x / 4.0) * 4.0, 0.0, roundf(world_pos.z / 4.0) * 4.0)
	if not _terrain.is_on_buildable_plateau(snapped.x, snapped.z):
		return {"ok": false, "reason": "Must place on Solstice Ridge plateau"}

	var cost: float = float(TOOL_COSTS.get(active_tool, 100.0))
	if available_cash < cost:
		return {"ok": false, "reason": "Insufficient funds ($%d needed)" % int(cost)}

	var gy: float = _terrain.get_terrain_height(snapped.x, snapped.z)
	var pos := Vector3(snapped.x, gy, snapped.z)
	var placed_name: String = ""

	match active_tool:
		TOOL_PATH_COBBLE, TOOL_PATH_PLAZA:
			var cell := Vector2i(int(roundf(snapped.x / 4.0)), int(roundf(snapped.z / 4.0)))
			if path_cells.has(cell):
				return {"ok": false}
			place_path_cell(cell, active_tool, false, true)
			placed_name = "Promenade Path"
		TOOL_GYRO_PENDULUM:
			_spawn_gyro_pendulum(pos)
			placed_name = "Gyro Pendulum"
		TOOL_DROP_TOWER:
			_spawn_drop_tower(pos)
			placed_name = "Apex Drop Tower"
		TOOL_BISTRO:
			_spawn_bistro_terrace(pos)
			placed_name = "Bistro Terrace"
		TOOL_MERCH:
			_spawn_kinetic_merch(pos)
			placed_name = "Kinetic Merch & Restrooms"
		TOOL_PINE_GROVE:
			_spawn_pine_grove(pos)
			placed_name = "Alpine Pine Grove"
		TOOL_LANTERN:
			_spawn_streetlamp(pos)
			placed_name = "Plaza Streetlamp"
		TOOL_SCULPTURE:
			_spawn_sculpture(pos)
			placed_name = "Kinetic Sculpture"

	structure_placed.emit(active_tool, placed_name, cost)
	return {"ok": true, "cost": cost, "name": placed_name}


func place_path_cell(cell: Vector2i, kind: String, silent: bool, rebuild_curbs: bool = true) -> void:
	if path_cells.has(cell):
		return
	var wx: float = float(cell.x) * 4.0
	var wz: float = float(cell.y) * 4.0

	# Sample center + 4 corners so the leveled pad sits cleanly above any grass slope
	var max_y: float = _terrain.get_terrain_height(wx, wz)
	for ox in [-1.95, 1.95]:
		for oz in [-1.95, 1.95]:
			max_y = maxf(max_y, _terrain.get_terrain_height(wx + ox, wz + oz))

	var top_y: float = max_y + 0.16
	var pos := Vector3(wx, top_y, wz)
	path_cells[cell] = pos
	path_cell_kinds[cell] = kind
	path_points.append(pos)

	# Deep leveled stone foundation pad underneath so slopes never clip into walkways
	var pad := MeshInstance3D.new()
	pad.mesh = _path_pad_mesh
	pad.material_override = _mats.stone_curb
	pad.position = Vector3(wx, top_y - 0.56, wz)
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_paths_root.add_child(pad)

	# Textured PBR stone/cobblestone top paver slab
	var tile := MeshInstance3D.new()
	tile.mesh = _path_tile_mesh
	tile.material_override = _mats.plaza_asphalt if kind == TOOL_PATH_PLAZA else _mats.walkway_cobble
	tile.position = Vector3(wx, top_y - 0.06, wz)
	tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_paths_root.add_child(tile)

	if rebuild_curbs:
		_rebuild_perimeter_curbs()
	if not silent:
		scenic_score += 0.5


func _rebuild_perimeter_curbs() -> void:
	## Generates raised dressed stone curbs along all exposed outer edges of walkways/plazas
	## in a single batched ArrayMesh for minimal draw calls.
	for ch in _curbs_root.get_children():
		ch.queue_free()
	if path_cells.is_empty():
		return

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dirs: Array = [
		[Vector2i(1, 0), Vector3(1.98, 0.0, 0.0), Vector3(0.20, 0.20, 4.18)],
		[Vector2i(-1, 0), Vector3(-1.98, 0.0, 0.0), Vector3(0.20, 0.20, 4.18)],
		[Vector2i(0, 1), Vector3(0.0, 0.0, 1.98), Vector3(4.18, 0.20, 0.20)],
		[Vector2i(0, -1), Vector3(0.0, 0.0, -1.98), Vector3(4.18, 0.20, 0.20)],
	]
	for cell in path_cells.keys():
		var cpos: Vector3 = path_cells[cell]
		for d in dirs:
			var neighbor: Vector2i = cell + d[0]
			if not path_cells.has(neighbor):
				var off: Vector3 = d[1]
				var sz: Vector3 = d[2]
				TrackMeshBuilder._add_box_prism(
					st,
					Vector3(cpos.x + off.x, cpos.y + 0.04, cpos.z + off.z),
					Vector3.RIGHT, Vector3.UP, Vector3.FORWARD, sz
				)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	if mesh.get_surface_count() > 0:
		var inst := MeshInstance3D.new()
		inst.name = "PerimeterStoneCurbs"
		inst.mesh = mesh
		inst.material_override = _mats.stone_curb
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_curbs_root.add_child(inst)


func _spawn_gyro_pendulum(pos: Vector3) -> void:
	## Sculpted AAA Gyro Pendulum thrill ride:
	## - Stepped circular stone plaza deck with steel perimeter stanchions & warm LED ring
	## - Tapered cross-braced A-frame steel truss legs on bolted base flanges
	## - Sculpted octagonal metallic steel drive housing & aerodynamic counterweight
	## - Brushed-steel pendulum arm with LED accent channels
	## - Rotating spoked gondola ring with 12 individual contoured passenger seats,
	##   over-the-shoulder harness restraints, and sleek cyan/warm accent LEDs
	var root := Node3D.new()
	root.name = "GyroPendulum_%d" % _next_attr_id
	root.position = pos
	_rides_root.add_child(root)

	# 1. Stepped leveled concrete plaza deck + warm perimeter LED ring + stanchions
	var sub_base := MeshInstance3D.new()
	var sbcyl := CylinderMesh.new()
	sbcyl.top_radius = 6.1
	sbcyl.bottom_radius = 6.5
	sbcyl.height = 1.1
	sbcyl.radial_segments = 24
	sub_base.mesh = sbcyl
	sub_base.material_override = _mats.concrete_footer
	sub_base.position = Vector3(0.0, -0.25, 0.0)
	root.add_child(sub_base)

	var top_deck := MeshInstance3D.new()
	var tdcyl := CylinderMesh.new()
	tdcyl.top_radius = 5.6
	tdcyl.bottom_radius = 5.8
	tdcyl.height = 0.24
	tdcyl.radial_segments = 24
	top_deck.mesh = tdcyl
	top_deck.material_override = _mats.plaza_asphalt
	top_deck.position = Vector3(0.0, 0.38, 0.0)
	root.add_child(top_deck)

	var deck_led := MeshInstance3D.new()
	var dltorus := TorusMesh.new()
	dltorus.inner_radius = 5.58
	dltorus.outer_radius = 5.70
	dltorus.rings = 24
	dltorus.ring_segments = 6
	deck_led.mesh = dltorus
	deck_led.material_override = _mats.warm_led_trim
	deck_led.position = Vector3(0.0, 0.42, 0.0)
	root.add_child(deck_led)

	# 2. Tapered cross-braced A-frame steel truss legs (built cleanly with SurfaceTool)
	var st_truss := SurfaceTool.new()
	st_truss.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_flange := SurfaceTool.new()
	st_flange.begin(Mesh.PRIMITIVE_TRIANGLES)

	var top_y: float = 13.8
	var foot_coords: Array[Vector3] = [
		Vector3(-4.4, 0.48, -3.8),
		Vector3(4.4, 0.48, -3.8),
		Vector3(-4.4, 0.48, 3.8),
		Vector3(4.4, 0.48, 3.8),
	]
	var apex_coords: Array[Vector3] = [
		Vector3(-0.72, top_y, -1.35),
		Vector3(0.72, top_y, -1.35),
		Vector3(-0.72, top_y, 1.35),
		Vector3(0.72, top_y, 1.35),
	]
	for i in range(4):
		var fpt: Vector3 = foot_coords[i]
		var apt: Vector3 = apex_coords[i]
		# Tapered main tubular leg (wider at base, sleeker at top)
		_add_tapered_tube(st_truss, fpt, apt, 0.36, 0.22, 10)
		TrackMeshBuilder._add_bolted_base_flange(st_flange, fpt, 0.56)

	# Cross-bracing horizontal girders & diagonal X-struts on both Z-side A-frames
	for side_pair in [[0, 1], [2, 3]]:
		var ia: int = side_pair[0]
		var ib: int = side_pair[1]
		var fa: Vector3 = foot_coords[ia]
		var aa: Vector3 = apex_coords[ia]
		var fb: Vector3 = foot_coords[ib]
		var ab: Vector3 = apex_coords[ib]
		for frac in [0.28, 0.56, 0.82]:
			var pa: Vector3 = fa.lerp(aa, frac)
			var pb: Vector3 = fb.lerp(ab, frac)
			TrackMeshBuilder._add_vertical_column(st_truss, pa, pb, 0.12, 6)
		# Diagonal X-bracing between tiers
		TrackMeshBuilder._add_vertical_column(st_truss, fa.lerp(aa, 0.28), fb.lerp(ab, 0.56), 0.085, 6)
		TrackMeshBuilder._add_vertical_column(st_truss, fb.lerp(ab, 0.28), fa.lerp(aa, 0.56), 0.085, 6)
		TrackMeshBuilder._add_vertical_column(st_truss, fa.lerp(aa, 0.56), fb.lerp(ab, 0.82), 0.08, 6)
		TrackMeshBuilder._add_vertical_column(st_truss, fb.lerp(ab, 0.56), fa.lerp(aa, 0.82), 0.08, 6)

	# Upper longitudinal tie beams connecting the two A-frames
	TrackMeshBuilder._add_vertical_column(st_truss, apex_coords[0], apex_coords[2], 0.18, 8)
	TrackMeshBuilder._add_vertical_column(st_truss, apex_coords[1], apex_coords[3], 0.18, 8)

	TrackMeshBuilder._commit_mesh(root, "AFrameTruss", st_truss, _mats.arch_dark_steel, true)
	TrackMeshBuilder._commit_mesh(root, "AFrameFlanges", st_flange, _mats.steel_flange, true)

	# 3. Sculpted metallic steel drive housing at top apex (chamfered octagonal nacelle + bearing caps)
	var drive_housing := MeshInstance3D.new()
	var dh_cyl := CylinderMesh.new()
	dh_cyl.top_radius = 0.96
	dh_cyl.bottom_radius = 1.04
	dh_cyl.height = 3.2
	dh_cyl.radial_segments = 8
	drive_housing.mesh = dh_cyl
	drive_housing.material_override = _mats.arch_dark_steel
	drive_housing.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	drive_housing.position = Vector3(0.0, top_y, 0.0)
	root.add_child(drive_housing)

	# Brushed steel end-caps & crimson accent bands on drive housing
	for sz in [-1.0, 1.0]:
		var cap := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.62
		cm.bottom_radius = 0.88
		cm.height = 0.45
		cm.radial_segments = 12
		cap.mesh = cm
		cap.material_override = _mats.spine_titanium
		cap.rotation_degrees = Vector3(90.0 * sz, 0.0, 0.0)
		cap.position = Vector3(0.0, top_y, sz * 1.78)
		root.add_child(cap)

		var band := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 1.06
		bm.bottom_radius = 1.06
		bm.height = 0.22
		bm.radial_segments = 12
		band.mesh = bm
		band.material_override = _mats.spine_crimson
		band.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		band.position = Vector3(0.0, top_y, sz * 1.12)
		root.add_child(band)

	# 4. Swinging pendulum arm pivot
	var pivot := Node3D.new()
	pivot.name = "PendulumPivot"
	pivot.position = Vector3(0.0, top_y, 0.0)
	root.add_child(pivot)

	# Brushed-steel tapered pendulum arm + structural flange ribs + glowing LED strip
	var arm := MeshInstance3D.new()
	var arm_mesh := CylinderMesh.new()
	arm_mesh.top_radius = 0.34
	arm_mesh.bottom_radius = 0.24
	arm_mesh.height = 11.4
	arm_mesh.radial_segments = 10
	arm.mesh = arm_mesh
	arm.material_override = _mats.spine_titanium
	arm.position = Vector3(0.0, -5.3, 0.0)
	pivot.add_child(arm)

	for sx in [-1.0, 1.0]:
		var arm_led := MeshInstance3D.new()
		var albox := BoxMesh.new()
		albox.size = Vector3(0.08, 9.2, 0.10)
		arm_led.mesh = albox
		arm_led.material_override = _mats.track_led_mat
		arm_led.position = Vector3(sx * 0.30, -5.2, 0.0)
		pivot.add_child(arm_led)

	# Sculpted aerodynamic tapered counterweight above axle (replaces boxy red cube!)
	var cw_neck := MeshInstance3D.new()
	var cwn := CylinderMesh.new()
	cwn.top_radius = 0.32
	cwn.bottom_radius = 0.26
	cwn.height = 1.9
	cwn.radial_segments = 8
	cw_neck.mesh = cwn
	cw_neck.material_override = _mats.spine_titanium
	cw_neck.position = Vector3(0.0, 1.15, 0.0)
	pivot.add_child(cw_neck)

	var cw_pod := MeshInstance3D.new()
	var cwp := CylinderMesh.new()
	cwp.top_radius = 0.58
	cwp.bottom_radius = 1.08
	cwp.height = 1.45
	cwp.radial_segments = 8
	cw_pod.mesh = cwp
	cw_pod.material_override = _mats.arch_dark_steel
	cw_pod.position = Vector3(0.0, 2.35, 0.0)
	pivot.add_child(cw_pod)

	var cw_trim := MeshInstance3D.new()
	var cwt := CylinderMesh.new()
	cwt.top_radius = 1.10
	cwt.bottom_radius = 1.10
	cwt.height = 0.22
	cwt.radial_segments = 8
	cw_trim.mesh = cwt
	cw_trim.material_override = _mats.spine_crimson
	cw_trim.position = Vector3(0.0, 1.85, 0.0)
	pivot.add_child(cw_trim)

	# 5. Rotating gondola ring with 12 contoured passenger seats, OTS restraints & sleek accent LEDs
	var gondola := Node3D.new()
	gondola.name = "Gondola"
	gondola.position = Vector3(0.0, -10.8, 0.0)
	pivot.add_child(gondola)

	# Central brushed-steel hub
	var hub := MeshInstance3D.new()
	var hcyl := CylinderMesh.new()
	hcyl.top_radius = 0.85
	hcyl.bottom_radius = 0.95
	hcyl.height = 0.72
	hcyl.radial_segments = 12
	hub.mesh = hcyl
	hub.material_override = _mats.spine_titanium
	gondola.add_child(hub)

	# 8 radial structural spokes connecting hub to outer passenger ring
	for sp_i in range(8):
		var ang: float = float(sp_i) / 8.0 * TAU
		var spoke := MeshInstance3D.new()
		var spm := BoxMesh.new()
		spm.size = Vector3(0.16, 0.20, 2.55)
		spoke.mesh = spm
		spoke.material_override = _mats.arch_dark_steel
		spoke.rotation.y = ang
		spoke.position = Vector3(sin(ang) * 1.45, 0.02, cos(ang) * 1.45)
		gondola.add_child(spoke)

	# Outer metallic structural gondola ring
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.15
	torus.outer_radius = 2.85
	torus.rings = 24
	torus.ring_segments = 10
	ring.mesh = torus
	ring.material_override = _mats.arch_dark_steel
	gondola.add_child(ring)

	# Sleek accent LED rings (cyan upper + warm lower halo)
	var led_ring := MeshInstance3D.new()
	var ltorus := TorusMesh.new()
	ltorus.inner_radius = 2.80
	ltorus.outer_radius = 2.94
	ltorus.rings = 24
	ltorus.ring_segments = 6
	led_ring.mesh = ltorus
	led_ring.material_override = _mats.track_led_mat
	led_ring.position = Vector3(0.0, 0.16, 0.0)
	gondola.add_child(led_ring)

	var warm_ring := MeshInstance3D.new()
	var wtorus := TorusMesh.new()
	wtorus.inner_radius = 2.74
	wtorus.outer_radius = 2.86
	wtorus.rings = 24
	wtorus.ring_segments = 6
	warm_ring.mesh = wtorus
	warm_ring.material_override = _mats.warm_led_trim
	warm_ring.position = Vector3(0.0, -0.24, 0.0)
	gondola.add_child(warm_ring)

	# 12 individual contoured passenger seats with over-the-shoulder harness restraints
	var seat_mat := StandardMaterial3D.new()
	seat_mat.albedo_color = Color(0.16, 0.18, 0.22)
	seat_mat.roughness = 0.55

	var seat_count: int = 12
	for si in range(seat_count):
		var a: float = float(si) / float(seat_count) * TAU
		var seat_root := Node3D.new()
		seat_root.position = Vector3(sin(a) * 2.55, -0.18, cos(a) * 2.55)
		seat_root.rotation.y = a
		gondola.add_child(seat_root)

		# Contoured seat bucket pan
		var pan := MeshInstance3D.new()
		var pan_m := BoxMesh.new()
		pan_m.size = Vector3(0.46, 0.12, 0.44)
		pan.mesh = pan_m
		pan.material_override = seat_mat
		pan.position = Vector3(0.0, -0.22, 0.18)
		seat_root.add_child(pan)

		# Ergonomic reclined backrest
		var back := MeshInstance3D.new()
		var back_m := BoxMesh.new()
		back_m.size = Vector3(0.44, 0.72, 0.12)
		back.mesh = back_m
		back.material_override = _mats.spine_crimson
		back.rotation_degrees.x = -12.0
		back.position = Vector3(0.0, 0.14, 0.0)
		seat_root.add_child(back)

		# Over-the-shoulder twin harness restraint bars (crimson/titanium)
		for hs in [-0.14, 0.14]:
			var har := MeshInstance3D.new()
			var hm := BoxMesh.new()
			hm.size = Vector3(0.06, 0.46, 0.08)
			har.mesh = hm
			har.material_override = _mats.spine_titanium
			har.rotation_degrees.x = 18.0
			har.position = Vector3(hs, 0.22, 0.18)
			seat_root.add_child(har)

	# Visible stanchion queue corral at the Gyro Pendulum entrance
	var gyro_slots: Array[Vector3] = _build_flat_ride_queue_corral(root, pos, Vector3(0.0, 0.0, -7.2))

	var attr: Dictionary = {
		"id": _next_attr_id,
		"kind": TOOL_GYRO_PENDULUM,
		"name": "Gyro Pendulum",
		"root": root,
		"pos": pos,
		"pivot": pivot,
		"gondola": gondola,
		"queue_slots": gyro_slots,
		"phase": randf_range(0.0, TAU),
		"ticket_price": 9.0,
		"adrenaline": 76.0,
		"comfort": 78.0,
		"flow": 80.0,
		"open": true,
	}
	_next_attr_id += 1
	attractions.append(attr)
	scenic_score += 12.0


func _build_flat_ride_queue_corral(parent: Node3D, ride_world_pos: Vector3, local_offset: Vector3) -> Array[Vector3]:
	## Builds a compact visible 2-lane stanchion queue line at a flat ride entrance and returns
	## world-space standing positions for queuing guests.
	var slots: Array[Vector3] = []
	var q_root := Node3D.new()
	q_root.name = "RideQueueCorral"
	q_root.position = local_offset
	parent.add_child(q_root)

	var st_posts := SurfaceTool.new()
	st_posts.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_ropes := SurfaceTool.new()
	st_ropes.begin(Mesh.PRIMITIVE_TRIANGLES)

	var xs: Array[float] = [-1.8, -0.6, 0.6, 1.8]
	var zs: Array[float] = [-1.1, 0.0, 1.1]
	for iz in range(zs.size()):
		var lz: float = zs[iz]
		for ix in range(xs.size()):
			var lx: float = xs[ix]
			TrackMeshBuilder._add_vertical_column(st_posts, Vector3(lx, 0.0, lz), Vector3(lx, 0.98, lz), 0.04, 6)
			TrackMeshBuilder._add_box_prism(st_posts, Vector3(lx, 0.03, lz), Vector3.RIGHT, Vector3.UP, Vector3.FORWARD, Vector3(0.20, 0.06, 0.20))
			if ix < xs.size() - 1:
				var skip_mid: bool = (iz == 1 and ix == 0)
				if not skip_mid:
					TrackMeshBuilder._add_vertical_column(st_ropes, Vector3(lx, 0.80, lz), Vector3(xs[ix + 1], 0.80, lz), 0.024, 5)
	# End cap on right
	TrackMeshBuilder._add_vertical_column(st_ropes, Vector3(1.8, 0.80, -1.1), Vector3(1.8, 0.80, 1.1), 0.024, 5)

	TrackMeshBuilder._commit_mesh(q_root, "FlatQueuePosts", st_posts, _mats.arch_dark_steel, false)
	TrackMeshBuilder._commit_mesh(q_root, "FlatQueueRopes", st_ropes, _mats.stanchion_rope_mat, false)

	var local_pts: Array[Vector3] = [
		Vector3(-1.2, 0.0, 0.55),
		Vector3(0.0, 0.0, 0.55),
		Vector3(1.2, 0.0, 0.55),
		Vector3(1.2, 0.0, -0.55),
		Vector3(0.0, 0.0, -0.55),
		Vector3(-1.2, 0.0, -0.55),
	]
	for lp in local_pts:
		var wp: Vector3 = ride_world_pos + local_offset + lp
		wp.y = _terrain.get_terrain_height(wp.x, wp.z) + 0.1
		slots.append(wp)
	return slots


func _add_tapered_tube(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float, sides: int) -> void:
	var axis: Vector3 = (p1 - p0).normalized()
	var ref_v := Vector3.RIGHT if absf(axis.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var right: Vector3 = axis.cross(ref_v).normalized()
	var up: Vector3 = right.cross(axis).normalized()
	for s in range(sides):
		var a0: float = float(s) / float(sides) * TAU
		var a1: float = float(s + 1) / float(sides) * TAU
		var v00: Vector3 = p0 + (right * cos(a0) + up * sin(a0)) * r0
		var v01: Vector3 = p0 + (right * cos(a1) + up * sin(a1)) * r0
		var v10: Vector3 = p1 + (right * cos(a0) + up * sin(a0)) * r1
		var v11: Vector3 = p1 + (right * cos(a1) + up * sin(a1)) * r1
		TrackMeshBuilder._extrude_quad(st, v00, v01, v11, v10)


func _spawn_drop_tower(pos: Vector3) -> void:
	## Sculpted AAA "Apex Drop Tower" flat ride:
	## - Stepped circular plaza deck with warm perimeter LED ring & stanchion queue corral
	## - Tapered galvanized steel mast with dual guide rails & burnished copper eddy-current brake fins
	## - 10-seat circular drop carriage with over-the-shoulder restraints & visible cheering riders
	## - Realistic 5-phase cycle: Boarding -> Winch-Up -> Peak Suspense Pause -> Magnetic Free-Fall -> Eddy-Current Braking
	var root := Node3D.new()
	root.name = "ApexDropTower_%d" % _next_attr_id
	root.position = pos
	_rides_root.add_child(root)

	# 1. Stepped circular foundation deck & warm perimeter LED ring
	var base := MeshInstance3D.new()
	var bcyl := CylinderMesh.new()
	bcyl.top_radius = 4.6
	bcyl.bottom_radius = 5.0
	bcyl.height = 1.1
	bcyl.radial_segments = 20
	base.mesh = bcyl
	base.material_override = _mats.concrete_footer
	base.position = Vector3(0.0, -0.22, 0.0)
	root.add_child(base)

	var deck := MeshInstance3D.new()
	var dcyl := CylinderMesh.new()
	dcyl.top_radius = 4.2
	dcyl.bottom_radius = 4.35
	dcyl.height = 0.22
	dcyl.radial_segments = 20
	deck.mesh = dcyl
	deck.material_override = _mats.plaza_asphalt
	deck.position = Vector3(0.0, 0.42, 0.0)
	root.add_child(deck)

	var deck_led := MeshInstance3D.new()
	var dlt := TorusMesh.new()
	dlt.inner_radius = 4.18
	dlt.outer_radius = 4.30
	dlt.rings = 20
	dlt.ring_segments = 6
	deck_led.mesh = dlt
	deck_led.material_override = _mats.warm_led_trim
	deck_led.position = Vector3(0.0, 0.46, 0.0)
	root.add_child(deck_led)

	# 2. Tapered main steel mast + vertical guide rails + glowing LED channels
	var mast := MeshInstance3D.new()
	var mcyl := CylinderMesh.new()
	mcyl.top_radius = 0.82
	mcyl.bottom_radius = 1.16
	mcyl.height = 34.4
	mcyl.radial_segments = 12
	mast.mesh = mcyl
	mast.material_override = _mats.support_steel
	mast.position = Vector3(0.0, 17.5, 0.0)
	root.add_child(mast)

	# 4 vertical guide rails & glowing cyan/warm LED accent channels
	for ri in range(4):
		var ang: float = float(ri) * PI * 0.5
		var rail := MeshInstance3D.new()
		var rbox := BoxMesh.new()
		rbox.size = Vector3(0.14, 33.4, 0.14)
		rail.mesh = rbox
		rail.material_override = _mats.rail_steel
		rail.position = Vector3(cos(ang) * 1.04, 17.2, sin(ang) * 1.04)
		root.add_child(rail)

		var strip := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(0.10, 32.4, 0.10)
		strip.mesh = sbox
		strip.material_override = _mats.warm_led_trim if ri % 2 == 0 else _mats.track_led_mat
		strip.position = Vector3(cos(ang + 0.35) * 0.98, 17.2, sin(ang + 0.35) * 0.98)
		root.add_child(strip)

	# 3. Burnished copper eddy-current magnetic brake fins in the lower braking zone (y = 2.0m..11.0m)
	for fi in range(4):
		var ang: float = float(fi) * PI * 0.5 + PI * 0.25
		var fin := MeshInstance3D.new()
		var fbox := BoxMesh.new()
		fbox.size = Vector3(0.10, 8.8, 0.42)
		fin.mesh = fbox
		fin.material_override = _mats.copper_brake_mat
		fin.rotation.y = -ang
		fin.position = Vector3(cos(ang) * 1.24, 6.4, sin(ang) * 1.24)
		root.add_child(fin)

	# 4. Sculpted crown nacelle & glowing aviation beacon
	var crown := MeshInstance3D.new()
	var ccyl := CylinderMesh.new()
	ccyl.top_radius = 1.75
	ccyl.bottom_radius = 1.12
	ccyl.height = 1.9
	ccyl.radial_segments = 10
	crown.mesh = ccyl
	crown.material_override = _mats.arch_dark_steel
	crown.position = Vector3(0.0, 35.0, 0.0)
	root.add_child(crown)

	var crown_led := MeshInstance3D.new()
	var clt := TorusMesh.new()
	clt.inner_radius = 1.66
	clt.outer_radius = 1.80
	clt.rings = 16
	clt.ring_segments = 6
	crown_led.mesh = clt
	crown_led.material_override = _mats.track_led_mat
	crown_led.position = Vector3(0.0, 35.75, 0.0)
	root.add_child(crown_led)

	var beacon := MeshInstance3D.new()
	var bsph := SphereMesh.new()
	bsph.radius = 0.62
	bsph.height = 1.24
	beacon.mesh = bsph
	beacon.material_override = _mats.lantern_glow_mat
	beacon.position = Vector3(0.0, 36.4, 0.0)
	root.add_child(beacon)

	# 5. Drop Carriage with 10 contoured passenger seats, OTS restraints & seated riders
	var carriage := Node3D.new()
	carriage.name = "DropCarriage"
	carriage.position = Vector3(0.0, 2.2, 0.0)
	root.add_child(carriage)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.38
	torus.outer_radius = 2.45
	torus.rings = 20
	torus.ring_segments = 10
	ring.mesh = torus
	ring.material_override = _mats.arch_dark_steel
	carriage.add_child(ring)

	var c_led := MeshInstance3D.new()
	var cltorus := TorusMesh.new()
	cltorus.inner_radius = 2.42
	cltorus.outer_radius = 2.55
	cltorus.rings = 20
	cltorus.ring_segments = 6
	c_led.mesh = cltorus
	c_led.material_override = _mats.track_led_mat
	c_led.position = Vector3(0.0, 0.14, 0.0)
	carriage.add_child(c_led)

	var rider_arms: Array[Node3D] = []
	var shirt_cols: Array[Color] = [
		Color(0.20, 0.58, 0.90), Color(0.90, 0.34, 0.24), Color(0.22, 0.76, 0.54),
		Color(0.94, 0.74, 0.20), Color(0.72, 0.36, 0.84),
	]
	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.86, 0.68, 0.55)
	skin_mat.roughness = 0.6

	var seat_count: int = 10
	for si in range(seat_count):
		var a: float = float(si) / float(seat_count) * TAU
		var seat_r := Node3D.new()
		seat_r.position = Vector3(sin(a) * 2.28, 0.0, cos(a) * 2.28)
		seat_r.rotation.y = a
		carriage.add_child(seat_r)

		var back := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.42, 0.74, 0.12)
		back.mesh = bm
		back.material_override = _mats.spine_crimson
		back.position = Vector3(0.0, 0.16, 0.0)
		seat_r.add_child(back)

		# Seated passenger on drop tower carriage
		var smat := StandardMaterial3D.new()
		smat.albedo_color = shirt_cols[si % shirt_cols.size()]
		smat.roughness = 0.65

		var torso := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.32, 0.44, 0.20)
		torso.mesh = tm
		torso.material_override = smat
		torso.position = Vector3(0.0, 0.16, 0.18)
		seat_r.add_child(torso)

		var head := MeshInstance3D.new()
		var hm := SphereMesh.new()
		hm.radius = 0.13
		hm.height = 0.26
		hm.radial_segments = 6
		hm.rings = 4
		head.mesh = hm
		head.material_override = skin_mat
		head.position = Vector3(0.0, 0.50, 0.18)
		seat_r.add_child(head)

		var arms_p := Node3D.new()
		arms_p.position = Vector3(0.0, 0.34, 0.18)
		seat_r.add_child(arms_p)
		rider_arms.append(arms_p)
		for side_a in [-1.0, 1.0]:
			var arm := MeshInstance3D.new()
			var am := BoxMesh.new()
			am.size = Vector3(0.09, 0.36, 0.09)
			arm.mesh = am
			arm.material_override = smat
			arm.position = Vector3(side_a * 0.20, -0.15, 0.04)
			arms_p.add_child(arm)

	# Visible stanchion queue corral at the Drop Tower entrance
	var drop_slots: Array[Vector3] = _build_flat_ride_queue_corral(root, pos, Vector3(0.0, 0.0, 5.8))

	var attr: Dictionary = {
		"id": _next_attr_id,
		"kind": TOOL_DROP_TOWER,
		"name": "Apex Drop Tower",
		"root": root,
		"pos": pos,
		"carriage": carriage,
		"rider_arms": rider_arms,
		"queue_slots": drop_slots,
		"phase_state": "boarding",
		"phase_t": 0.0,
		"carriage_y": 2.2,
		"drop_vel": 0.0,
		"arm_blend": 0.0,
		"ticket_price": 11.0,
		"adrenaline": 88.0,
		"comfort": 74.0,
		"flow": 84.0,
		"open": true,
	}
	_next_attr_id += 1
	attractions.append(attr)
	scenic_score += 15.0


func _spawn_bistro_terrace(pos: Vector3) -> void:
	## Sleek alpine-coastal steel-and-glass Bistro Terrace pavilion with leveled stone plinth,
	## dark steel structural frame, warm slatted cedar soffit, warm LED eave trim & terrace rail.
	var root := Node3D.new()
	root.name = "BistroTerrace_%d" % _next_attr_id
	root.position = pos
	_rides_root.add_child(root)

	# Leveled stone foundation plinth extending down into terrain
	var plinth := MeshInstance3D.new()
	var pbox := BoxMesh.new()
	pbox.size = Vector3(9.2, 1.1, 7.6)
	plinth.mesh = pbox
	plinth.material_override = _mats.concrete_footer
	plinth.position = Vector3(0.0, -0.32, 0.0)
	root.add_child(plinth)

	# Warm cedar terrace deck
	var deck := MeshInstance3D.new()
	var dbox := BoxMesh.new()
	dbox.size = Vector3(8.8, 0.22, 7.2)
	deck.mesh = dbox
	deck.material_override = _mats.arch_timber
	deck.position = Vector3(0.0, 0.30, 0.0)
	root.add_child(deck)

	# Dark steel corner & mid structural columns
	for cx in [-4.1, 0.0, 4.1]:
		for cz in [-3.2, 3.2]:
			if cx == 0.0 and cz > 0.0:
				continue
			var col := MeshInstance3D.new()
			var cbox := BoxMesh.new()
			cbox.size = Vector3(0.26, 3.7, 0.26)
			col.mesh = cbox
			col.material_override = _mats.arch_dark_steel
			col.position = Vector3(cx, 2.2, cz)
			root.add_child(col)

	# Floor-to-ceiling tinted architectural glass pavilion core
	var core := MeshInstance3D.new()
	var gbox := BoxMesh.new()
	gbox.size = Vector3(6.2, 3.35, 4.2)
	core.mesh = gbox
	core.material_override = _mats.arch_glass
	core.position = Vector3(0.0, 2.08, -0.8)
	root.add_child(core)

	# Warm glowing interior café service counter
	var counter := MeshInstance3D.new()
	var ctbox := BoxMesh.new()
	ctbox.size = Vector3(4.6, 1.05, 1.2)
	counter.mesh = ctbox
	counter.material_override = _mats.arch_timber
	counter.position = Vector3(0.0, 0.92, -0.6)
	root.add_child(counter)

	var warm_glow := MeshInstance3D.new()
	var wgbox := BoxMesh.new()
	wgbox.size = Vector3(4.8, 0.32, 0.24)
	warm_glow.mesh = wgbox
	warm_glow.material_override = _mats.station_light_mat
	warm_glow.position = Vector3(0.0, 3.35, -0.4)
	root.add_child(warm_glow)

	# Cantilevered dark steel roof fascia + warm slatted timber ceiling soffit
	var roof := MeshInstance3D.new()
	var rbox := BoxMesh.new()
	rbox.size = Vector3(10.0, 0.30, 8.4)
	roof.mesh = rbox
	roof.material_override = _mats.arch_dark_steel
	roof.position = Vector3(0.0, 4.12, 0.0)
	root.add_child(roof)

	var soffit := MeshInstance3D.new()
	var sfbox := BoxMesh.new()
	sfbox.size = Vector3(9.4, 0.14, 7.8)
	soffit.mesh = sfbox
	soffit.material_override = _mats.arch_slatted_timber
	soffit.position = Vector3(0.0, 3.92, 0.0)
	root.add_child(soffit)

	# Warm glowing LED eave trim around roof perimeter
	for ez in [-1.0, 1.0]:
		var e_led := MeshInstance3D.new()
		var elbox := BoxMesh.new()
		elbox.size = Vector3(9.9, 0.09, 0.10)
		e_led.mesh = elbox
		e_led.material_override = _mats.warm_led_trim
		e_led.position = Vector3(0.0, 3.98, ez * 4.20)
		root.add_child(e_led)

	# Minimalist backlit signage
	var lbl := Label3D.new()
	lbl.text = "BISTRO TERRACE"
	lbl.font_size = 38
	lbl.outline_size = 8
	lbl.modulate = Color(1.0, 0.92, 0.76)
	lbl.position = Vector3(0.0, 4.22, 4.26)
	root.add_child(lbl)

	pavilions.append({
		"id": _next_attr_id,
		"kind": TOOL_BISTRO,
		"name": "Bistro Terrace",
		"pos": pos,
		"price": 7.0,
		"restores": "hunger",
	})
	_next_attr_id += 1
	scenic_score += 8.0


func _spawn_kinetic_merch(pos: Vector3) -> void:
	## Sleek alpine-coastal steel-and-glass Kinetic Merch & Restrooms pavilion.
	var root := Node3D.new()
	root.name = "KineticMerch_%d" % _next_attr_id
	root.position = pos
	_rides_root.add_child(root)

	var plinth := MeshInstance3D.new()
	var pbox := BoxMesh.new()
	pbox.size = Vector3(8.4, 1.1, 6.8)
	plinth.mesh = pbox
	plinth.material_override = _mats.concrete_footer
	plinth.position = Vector3(0.0, -0.32, 0.0)
	root.add_child(plinth)

	var base := MeshInstance3D.new()
	var bbox := BoxMesh.new()
	bbox.size = Vector3(8.0, 0.22, 6.4)
	base.mesh = bbox
	base.material_override = _mats.plaza_asphalt
	base.position = Vector3(0.0, 0.30, 0.0)
	root.add_child(base)

	# Dark steel corner columns + rear dark steel core + front glass showcase
	for cx in [-3.4, 3.4]:
		for cz in [-2.6, 2.6]:
			var col := MeshInstance3D.new()
			var cbox := BoxMesh.new()
			cbox.size = Vector3(0.28, 3.65, 0.28)
			col.mesh = cbox
			col.material_override = _mats.arch_dark_steel
			col.position = Vector3(cx, 2.18, cz)
			root.add_child(col)

	var rear_core := MeshInstance3D.new()
	var rcbox := BoxMesh.new()
	rcbox.size = Vector3(6.4, 3.4, 2.4)
	rear_core.mesh = rcbox
	rear_core.material_override = _mats.arch_dark_steel
	rear_core.position = Vector3(0.0, 2.10, -1.2)
	root.add_child(rear_core)

	var window := MeshInstance3D.new()
	var wbox := BoxMesh.new()
	wbox.size = Vector3(6.2, 3.1, 2.8)
	window.mesh = wbox
	window.material_override = _mats.arch_glass
	window.position = Vector3(0.0, 1.98, 0.9)
	root.add_child(window)

	var roof := MeshInstance3D.new()
	var rbox := BoxMesh.new()
	rbox.size = Vector3(8.8, 0.30, 7.2)
	roof.mesh = rbox
	roof.material_override = _mats.arch_dark_steel
	roof.position = Vector3(0.0, 4.08, 0.0)
	root.add_child(roof)

	var soffit := MeshInstance3D.new()
	var sfbox := BoxMesh.new()
	sfbox.size = Vector3(8.2, 0.14, 6.6)
	soffit.mesh = sfbox
	soffit.material_override = _mats.arch_slatted_timber
	soffit.position = Vector3(0.0, 3.88, 0.0)
	root.add_child(soffit)

	var neon := MeshInstance3D.new()
	var nbox := BoxMesh.new()
	nbox.size = Vector3(8.7, 0.09, 0.10)
	neon.mesh = nbox
	neon.material_override = _mats.warm_led_trim
	neon.position = Vector3(0.0, 3.94, 3.60)
	root.add_child(neon)

	var lbl := Label3D.new()
	lbl.text = "KINETIC MERCH"
	lbl.font_size = 36
	lbl.outline_size = 8
	lbl.modulate = Color(1.0, 0.92, 0.76)
	lbl.position = Vector3(0.0, 4.18, 3.66)
	root.add_child(lbl)

	pavilions.append({
		"id": _next_attr_id,
		"kind": TOOL_MERCH,
		"name": "Kinetic Merch & Restrooms",
		"pos": pos,
		"price": 9.0,
		"restores": "comfort",
	})
	_next_attr_id += 1
	scenic_score += 7.0


func _spawn_streetlamp(pos: Vector3) -> void:
	## Sleek architectural coastal plaza lamp with tapered dark-steel mast, bolted base,
	## cantilevered luminaire hood, warm glowing diffuser, and subtle warm accent ring.
	var lamp := Node3D.new()
	lamp.position = pos
	_props_root.add_child(lamp)

	var base := MeshInstance3D.new()
	var bmesh := CylinderMesh.new()
	bmesh.top_radius = 0.18
	bmesh.bottom_radius = 0.24
	bmesh.height = 0.36
	bmesh.radial_segments = 8
	base.mesh = bmesh
	base.material_override = _mats.steel_flange
	base.position = Vector3(0.0, 0.18, 0.0)
	lamp.add_child(base)

	var pole := MeshInstance3D.new()
	var pcyl := CylinderMesh.new()
	pcyl.top_radius = 0.075
	pcyl.bottom_radius = 0.13
	pcyl.height = 4.3
	pcyl.radial_segments = 8
	pole.mesh = pcyl
	pole.material_override = _mats.arch_dark_steel
	pole.position = Vector3(0.0, 2.2, 0.0)
	lamp.add_child(pole)

	# Architectural lantern hood + warm glowing diffuser + warm post accent ring
	var hood := MeshInstance3D.new()
	var hmesh := CylinderMesh.new()
	hmesh.top_radius = 0.22
	hmesh.bottom_radius = 0.44
	hmesh.height = 0.22
	hmesh.radial_segments = 8
	hood.mesh = hmesh
	hood.material_override = _mats.arch_dark_steel
	hood.position = Vector3(0.0, 4.55, 0.0)
	lamp.add_child(hood)

	var diffuser := MeshInstance3D.new()
	var dmesh := CylinderMesh.new()
	dmesh.top_radius = 0.30
	dmesh.bottom_radius = 0.22
	dmesh.height = 0.38
	dmesh.radial_segments = 8
	diffuser.mesh = dmesh
	diffuser.material_override = _mats.lantern_glow_mat
	diffuser.position = Vector3(0.0, 4.28, 0.0)
	lamp.add_child(diffuser)

	var ring := MeshInstance3D.new()
	var rmesh := CylinderMesh.new()
	rmesh.top_radius = 0.105
	rmesh.bottom_radius = 0.105
	rmesh.height = 0.08
	rmesh.radial_segments = 8
	ring.mesh = rmesh
	ring.material_override = _mats.warm_led_trim
	ring.position = Vector3(0.0, 3.65, 0.0)
	lamp.add_child(ring)
	placed_props.append({"kind": TOOL_LANTERN, "pos": pos})
	scenic_score += 2.5


func _spawn_pine_grove(pos: Vector3) -> void:
	## Places a sculpted multi-tiered coastal conifer grove with textured bark trunks.
	var grove := Node3D.new()
	grove.position = pos
	_props_root.add_child(grove)

	var entries: Array = [
		{"off": Vector2(0.0, 0.0), "sc": 0.92, "rot": 0.2, "col": Color(0.10, 0.24, 0.13)},
		{"off": Vector2(1.9, 1.3), "sc": 0.78, "rot": 2.1, "col": Color(0.13, 0.28, 0.15)},
		{"off": Vector2(-1.7, 1.5), "sc": 0.84, "rot": 4.0, "col": Color(0.09, 0.21, 0.14)},
	]
	for e in entries:
		var off: Vector2 = e["off"]
		var sc: float = float(e["sc"])
		var tree_node := Node3D.new()
		tree_node.position = Vector3(off.x, -0.2, off.y)
		tree_node.rotation.y = float(e["rot"])
		tree_node.scale = Vector3(sc, sc, sc)
		grove.add_child(tree_node)

		var trunk := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.13
		tm.bottom_radius = 0.34
		tm.height = 4.0
		tm.radial_segments = 8
		trunk.mesh = tm
		trunk.material_override = _mats.bark_mat
		trunk.position = Vector3(0.0, 1.9, 0.0)
		tree_node.add_child(trunk)

		var canopy := MeshInstance3D.new()
		canopy.mesh = _shared_conifer_mesh
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = e["col"]
		cmat.vertex_color_use_as_albedo = true
		cmat.roughness = 0.86
		canopy.material_override = cmat
		tree_node.add_child(canopy)
	placed_props.append({"kind": TOOL_PINE_GROVE, "pos": pos})
	scenic_score += 5.0


func _spawn_sculpture(pos: Vector3) -> void:
	var sc := Node3D.new()
	sc.position = pos
	_props_root.add_child(sc)

	var plinth := MeshInstance3D.new()
	var pcyl := CylinderMesh.new()
	pcyl.top_radius = 1.6
	pcyl.bottom_radius = 1.9
	pcyl.height = 0.72
	plinth.mesh = pcyl
	plinth.material_override = _mats.concrete_footer
	plinth.position = Vector3(0.0, 0.36, 0.0)
	sc.add_child(plinth)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.05
	torus.outer_radius = 1.35
	ring.mesh = torus
	ring.material_override = _mats.rail_steel
	ring.rotation_degrees = Vector3(72.0, 24.0, 0.0)
	ring.position = Vector3(0.0, 2.38, 0.0)
	sc.add_child(ring)

	var core := MeshInstance3D.new()
	var csph := SphereMesh.new()
	csph.radius = 0.42
	csph.height = 0.84
	core.mesh = csph
	core.material_override = _mats.warm_led_trim
	core.position = Vector3(0.0, 2.38, 0.0)
	sc.add_child(core)
	placed_props.append({"kind": TOOL_SCULPTURE, "pos": pos})
	scenic_score += 9.0


func _spawn_promenade_fountain(pos: Vector3) -> void:
	## Sleek modern architectural stone water fountain in the main promenade:
	## - Stepped circular/octagonal dressed granite basin & beveled coping rim
	## - Dark slate pool floor with translucent shimmering aquamarine water surface
	## - Sculpted central stone monolith & tiered spillway bowl
	## - Animated arching crystalline water jets
	## - Concentric underwater cyan & warm amber LED rings + night-scaled OmniLight3D
	var f_root := Node3D.new()
	f_root.name = "PromenadeStoneFountain"
	f_root.position = pos
	_props_root.add_child(f_root)

	# 1. Stepped dressed stone outer basin plinth & beveled coping wall
	var plinth := MeshInstance3D.new()
	var pl_cyl := CylinderMesh.new()
	pl_cyl.top_radius = 3.45
	pl_cyl.bottom_radius = 3.72
	pl_cyl.height = 0.72
	pl_cyl.radial_segments = 16
	plinth.mesh = pl_cyl
	plinth.material_override = _mats.stone_curb
	plinth.position = Vector3(0.0, 0.24, 0.0)
	f_root.add_child(plinth)

	var rim := MeshInstance3D.new()
	var r_torus := TorusMesh.new()
	r_torus.inner_radius = 2.95
	r_torus.outer_radius = 3.48
	r_torus.rings = 24
	r_torus.ring_segments = 8
	rim.mesh = r_torus
	rim.material_override = _mats.stone_curb
	rim.position = Vector3(0.0, 0.66, 0.0)
	f_root.add_child(rim)

	# Dark architectural slate pool floor
	var pool_bed := MeshInstance3D.new()
	var pb_cyl := CylinderMesh.new()
	pb_cyl.top_radius = 3.05
	pb_cyl.bottom_radius = 3.05
	pb_cyl.height = 0.12
	pb_cyl.radial_segments = 20
	pool_bed.mesh = pb_cyl
	pool_bed.material_override = _mats.arch_dark_steel
	pool_bed.position = Vector3(0.0, 0.56, 0.0)
	f_root.add_child(pool_bed)

	# 2. Underwater cyan & warm LED accent rings (glow richly at Twilight & Night!)
	var cyan_ring := MeshInstance3D.new()
	var cr_t := TorusMesh.new()
	cr_t.inner_radius = 2.38
	cr_t.outer_radius = 2.54
	cr_t.rings = 24
	cr_t.ring_segments = 6
	cyan_ring.mesh = cr_t
	cyan_ring.material_override = _mats.fountain_led_cyan
	cyan_ring.position = Vector3(0.0, 0.62, 0.0)
	f_root.add_child(cyan_ring)

	var warm_ring := MeshInstance3D.new()
	var wr_t := TorusMesh.new()
	wr_t.inner_radius = 1.18
	wr_t.outer_radius = 1.32
	wr_t.rings = 20
	wr_t.ring_segments = 6
	warm_ring.mesh = wr_t
	warm_ring.material_override = _mats.fountain_led_warm
	warm_ring.position = Vector3(0.0, 0.63, 0.0)
	f_root.add_child(warm_ring)

	# 3. Shimmering translucent water pool surface
	var water := MeshInstance3D.new()
	var w_cyl := CylinderMesh.new()
	w_cyl.top_radius = 3.02
	w_cyl.bottom_radius = 3.02
	w_cyl.height = 0.10
	w_cyl.radial_segments = 20
	water.mesh = w_cyl
	water.material_override = _mats.fountain_water_mat
	water.position = Vector3(0.0, 0.69, 0.0)
	f_root.add_child(water)

	# 4. Sleek central tiered stone pedestal & upper spillway bowl
	var ped := MeshInstance3D.new()
	var pd_cyl := CylinderMesh.new()
	pd_cyl.top_radius = 0.68
	pd_cyl.bottom_radius = 0.96
	pd_cyl.height = 1.35
	pd_cyl.radial_segments = 12
	ped.mesh = pd_cyl
	ped.material_override = _mats.stone_curb
	ped.position = Vector3(0.0, 1.18, 0.0)
	f_root.add_child(ped)

	var bowl := MeshInstance3D.new()
	var bw_cyl := CylinderMesh.new()
	bw_cyl.top_radius = 1.24
	bw_cyl.bottom_radius = 0.52
	bw_cyl.height = 0.36
	bw_cyl.radial_segments = 16
	bowl.mesh = bw_cyl
	bowl.material_override = _mats.concrete_footer
	bowl.position = Vector3(0.0, 1.78, 0.0)
	f_root.add_child(bowl)

	var bowl_led := MeshInstance3D.new()
	var bl_t := TorusMesh.new()
	bl_t.inner_radius = 0.96
	bl_t.outer_radius = 1.08
	bl_t.rings = 16
	bl_t.ring_segments = 6
	bowl_led.mesh = bl_t
	bowl_led.material_override = _mats.fountain_led_cyan
	bowl_led.position = Vector3(0.0, 1.94, 0.0)
	f_root.add_child(bowl_led)

	# 5. Animated crystalline water jets (central plume + 8 perimeter arching jets)
	var central_plume := MeshInstance3D.new()
	var cp_cyl := CylinderMesh.new()
	cp_cyl.top_radius = 0.06
	cp_cyl.bottom_radius = 0.22
	cp_cyl.height = 1.75
	cp_cyl.radial_segments = 8
	central_plume.mesh = cp_cyl
	central_plume.material_override = _mats.fountain_water_mat
	central_plume.position = Vector3(0.0, 2.75, 0.0)
	f_root.add_child(central_plume)
	_fountain_jets.append(central_plume)

	for ji in range(8):
		var a: float = float(ji) / 8.0 * TAU
		var jet := MeshInstance3D.new()
		var j_cyl := CylinderMesh.new()
		j_cyl.top_radius = 0.035
		j_cyl.bottom_radius = 0.075
		j_cyl.height = 1.25
		j_cyl.radial_segments = 6
		jet.mesh = j_cyl
		jet.material_override = _mats.fountain_water_mat
		jet.position = Vector3(sin(a) * 1.82, 1.18, cos(a) * 1.82)
		jet.rotation.y = a
		jet.rotation.x = -0.44
		f_root.add_child(jet)
		_fountain_jets.append(jet)

	# 6. Underwater cyan/warm accent OmniLight3D (ramps cleanly at Twilight & Night)
	var u_light := OmniLight3D.new()
	u_light.name = "FountainUnderwaterLight"
	u_light.light_color = Color(0.28, 0.90, 1.0)
	u_light.light_energy = 0.15
	u_light.omni_range = 10.5
	u_light.shadow_enabled = false
	u_light.position = Vector3(0.0, 1.65, 0.0)
	f_root.add_child(u_light)
	_fountain_lights.append(u_light)

	scenic_score += 14.0


func set_night_factor(night_factor: float) -> void:
	var nf: float = clampf(night_factor, 0.0, 1.0)
	for lgt in _fountain_lights:
		if lgt != null and is_instance_valid(lgt):
			lgt.light_energy = lerpf(0.08, 1.45, nf)


func tick_flat_rides(dt: float, sim_speed: float) -> void:
	var eff_dt: float = dt * sim_speed
	if eff_dt <= 0.0:
		return

	# Animate promenade fountain water plumes gently
	_fountain_time += eff_dt * 3.4
	for ji in range(_fountain_jets.size()):
		var jet: Node3D = _fountain_jets[ji]
		if jet != null and is_instance_valid(jet):
			var pulse: float = 0.88 + 0.18 * sin(_fountain_time + float(ji) * 0.65)
			jet.scale = Vector3(1.0, pulse, 1.0)

	for attr in attractions:
		var kind: String = str(attr["kind"])
		if kind == TOOL_GYRO_PENDULUM:
			var phase: float = float(attr["phase"]) + eff_dt * 1.45
			attr["phase"] = phase
			var pivot: Node3D = attr["pivot"]
			var gondola: Node3D = attr["gondola"]
			pivot.rotation_degrees.x = sin(phase) * 76.0
			gondola.rotation.y += eff_dt * 2.2
		elif kind == TOOL_DROP_TOWER:
			_tick_drop_tower(attr, eff_dt)


func _tick_drop_tower(attr: Dictionary, eff_dt: float) -> void:
	## Realistic 5-phase Apex Drop Tower physics:
	## 1. boarding (2.0s at y=2.2m)
	## 2. winch_up (8.0s smooth motorized ascent with slow panoramic rotation to y=31.8m)
	## 3. peak_pause (2.2s suspense hold at the summit)
	## 4. free_fall (true 9.81 m/s^2 magnetic release drop down to eddy-current brake zone y=10.8m)
	## 5. eddy_brake (exponential magnetic deceleration to gentle stop at y=2.2m)
	var carriage: Node3D = attr["carriage"]
	var state: String = str(attr.get("phase_state", "boarding"))
	var pt: float = float(attr.get("phase_t", 0.0)) + eff_dt
	var y: float = float(attr.get("carriage_y", 2.2))
	var vel: float = float(attr.get("drop_vel", 0.0))
	var target_arms: float = 0.0

	if state == "boarding":
		y = 2.2
		vel = 0.0
		if pt >= 2.0:
			state = "winch_up"
			pt = 0.0
	elif state == "winch_up":
		var u: float = clampf(pt / 8.0, 0.0, 1.0)
		var smooth_u: float = u * u * (3.0 - 2.0 * u)
		y = lerpf(2.2, 31.8, smooth_u)
		carriage.rotation.y += eff_dt * 0.42
		if u >= 1.0:
			state = "peak_pause"
			pt = 0.0
	elif state == "peak_pause":
		y = 31.8
		vel = 0.0
		# Subtle anticipation settle right before magnetic clutch release
		if pt > 1.85:
			y = 31.8 - (pt - 1.85) * 0.12
		if pt >= 2.2:
			state = "free_fall"
			pt = 0.0
			vel = 0.0
	elif state == "free_fall":
		# True gravitational free-fall acceleration!
		vel += 9.81 * eff_dt
		y -= vel * eff_dt
		target_arms = 1.0
		if y <= 10.8:
			state = "eddy_brake"
			pt = 0.0
	elif state == "eddy_brake":
		# Eddy-current magnetic braking: velocity-proportional deceleration + smooth dock at 2.2m
		var dist_rem: float = maxf(y - 2.2, 0.05)
		var decel: float = maxf(vel * 2.55, (vel * vel) / (2.0 * dist_rem))
		vel = maxf(0.0, vel - decel * eff_dt)
		y = maxf(2.2, y - vel * eff_dt)
		target_arms = 0.45 if vel > 4.5 else 0.0
		if y <= 2.24 or (vel <= 0.25 and pt > 0.6):
			y = 2.2
			vel = 0.0
			state = "boarding"
			pt = 0.0

	attr["phase_state"] = state
	attr["phase_t"] = pt
	attr["carriage_y"] = y
	attr["drop_vel"] = vel
	carriage.position.y = y

	# Animate drop tower riders raising arms during free-fall!
	var arm_blend: float = lerpf(float(attr.get("arm_blend", 0.0)), target_arms, minf(eff_dt * 8.0, 1.0))
	attr["arm_blend"] = arm_blend
	var arms_arr: Variant = attr.get("rider_arms", [])
	if arms_arr is Array:
		var ang: float = lerpf(0.20, -2.70, arm_blend)
		for ap in arms_arr:
			if ap is Node3D and is_instance_valid(ap):
				(ap as Node3D).rotation.x = ang


# ==============================================================================
# PARK SERIALIZATION (SAVE / LOAD PARK)
# ==============================================================================

func serialize_park() -> Dictionary:
	var ser_paths: Array = []
	for cell in path_cells.keys():
		var c2: Vector2i = cell
		ser_paths.append([c2.x, c2.y, str(path_cell_kinds.get(c2, TOOL_PATH_COBBLE))])

	var ser_attrs: Array = []
	for a in attractions:
		var p: Vector3 = a["pos"]
		ser_attrs.append({
			"kind": str(a["kind"]),
			"x": snappedf(p.x, 0.01),
			"y": snappedf(p.y, 0.01),
			"z": snappedf(p.z, 0.01),
			"price": float(a.get("ticket_price", 10.0)),
		})

	var ser_pavs: Array = []
	for pv in pavilions:
		var p: Vector3 = pv["pos"]
		ser_pavs.append({
			"kind": str(pv["kind"]),
			"x": snappedf(p.x, 0.01),
			"y": snappedf(p.y, 0.01),
			"z": snappedf(p.z, 0.01),
		})

	var ser_props: Array = []
	for pr in placed_props:
		var p: Vector3 = pr["pos"]
		ser_props.append({
			"kind": str(pr["kind"]),
			"x": snappedf(p.x, 0.01),
			"y": snappedf(p.y, 0.01),
			"z": snappedf(p.z, 0.01),
		})

	return {
		"paths": ser_paths,
		"attractions": ser_attrs,
		"pavilions": ser_pavs,
		"props": ser_props,
	}


func load_serialized_park(data: Dictionary) -> void:
	set_tool(TOOL_NONE)
	for container in [_paths_root, _curbs_root, _rides_root, _props_root]:
		for ch in container.get_children():
			ch.queue_free()

	path_cells.clear()
	path_cell_kinds.clear()
	path_points.clear()
	attractions.clear()
	pavilions.clear()
	placed_props.clear()
	_fountain_jets.clear()
	_fountain_lights.clear()
	scenic_score = 0.0
	_next_attr_id = 100

	var raw_paths: Variant = data.get("paths", [])
	if raw_paths is Array:
		for item in raw_paths:
			if item is Array and (item as Array).size() >= 3:
				var arr: Array = item
				place_path_cell(Vector2i(int(arr[0]), int(arr[1])), str(arr[2]), true, false)
	_rebuild_perimeter_curbs()

	var raw_attrs: Variant = data.get("attractions", [])
	if raw_attrs is Array:
		for item in raw_attrs:
			if not (item is Dictionary):
				continue
			var d: Dictionary = item
			var pos := Vector3(float(d.get("x", 0.0)), float(d.get("y", 12.0)), float(d.get("z", 0.0)))
			var kind: String = str(d.get("kind", ""))
			if kind == TOOL_GYRO_PENDULUM:
				_spawn_gyro_pendulum(pos)
			elif kind == TOOL_DROP_TOWER:
				_spawn_drop_tower(pos)

	var raw_pavs: Variant = data.get("pavilions", [])
	if raw_pavs is Array:
		for item in raw_pavs:
			if not (item is Dictionary):
				continue
			var d: Dictionary = item
			var pos := Vector3(float(d.get("x", 0.0)), float(d.get("y", 12.0)), float(d.get("z", 0.0)))
			var kind: String = str(d.get("kind", ""))
			if kind == TOOL_BISTRO:
				_spawn_bistro_terrace(pos)
			elif kind == TOOL_MERCH:
				_spawn_kinetic_merch(pos)

	var raw_props: Variant = data.get("props", [])
	if raw_props is Array:
		for item in raw_props:
			if not (item is Dictionary):
				continue
			var d: Dictionary = item
			var pos := Vector3(float(d.get("x", 0.0)), float(d.get("y", 12.0)), float(d.get("z", 0.0)))
			var kind: String = str(d.get("kind", ""))
			if kind == TOOL_LANTERN:
				_spawn_streetlamp(pos)
			elif kind == TOOL_PINE_GROVE:
				_spawn_pine_grove(pos)
			elif kind == TOOL_SCULPTURE:
				_spawn_sculpture(pos)

	# Restore permanent promenade centerpiece fountain, benches & hedges
	_spawn_promenade_fountain(Vector3(-8.0, _terrain.get_terrain_height(-8.0, 0.0), 0.0))
	_build_starter_benches_and_hedges()
