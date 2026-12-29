class_name CoasterSystem
extends Node3D

## Manages all roller coasters in APEX KINETIC:
## - Pre-built signature cliffside hypercoaster "Valkyrie Arc" cycling on launch
## - True energy-conservation spline physics (gravity, rolling resistance, drag, chain lift,
##   LSM launch 0.5G-1.8G, eddy-current brakes)
## - Real-time G-Force calculator (Vertical G, Lateral G, Forward/Launch G) & track heatmaps
## - Interactive 3D Coaster Builder Mode with real-time ghost preview, Auto-Bank to Minimize
##   Lateral G, Auto-Complete Circuit, Undo, and Open/Test/Close states.

signal coaster_selected(coaster_id: int)
signal coasters_changed()
signal builder_state_changed(is_building: bool)

const STATE_CLOSED: int = 0
const STATE_TESTING: int = 1
const STATE_OPEN: int = 2

const GRAVITY: float = 9.81
const ROLLING_MU: float = 0.0085
const AERO_DRAG: float = 0.00055

const PRESET_NONE: String = ""
const PRESET_VERTICAL_LOOP: String = "vertical_loop"
const PRESET_CORKSCREW: String = "corkscrew"
const PRESET_ZERO_G_ROLL: String = "zero_g_roll"
const PRESET_BANKED_HELIX: String = "banked_helix"

var coasters: Array[Dictionary] = []
var selected_coaster_id: int = -1
var active_heatmap_mode: int = TrackMeshBuilder.HEATMAP_NONE

# Builder state
var is_building: bool = false
var building_coaster_id: int = -1
var placing_new_station: bool = false
var builder_seg_type: int = TrackMeshBuilder.SEG_STANDARD
var builder_length: float = 14.0
var builder_pitch_deg: float = 0.0
var builder_turn_deg: float = 0.0
var builder_bank_deg: float = 0.0
var builder_launch_g: float = 1.2
var builder_auto_bank: bool = true
var builder_preset: String = PRESET_NONE
var _undo_batch_sizes: Array[int] = []

var _mats: ProceduralMaterials
var _terrain: TerrainOcean
var _ghost_mesh_inst: MeshInstance3D
var _next_id: int = 1


func setup(shared_mats: ProceduralMaterials, terrain: TerrainOcean) -> void:
	_mats = shared_mats
	_terrain = terrain

	_ghost_mesh_inst = MeshInstance3D.new()
	_ghost_mesh_inst.name = "CoasterBuilderGhost"
	_ghost_mesh_inst.visible = false
	_ghost_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost_mesh_inst)

	_create_valkyrie_arc()


func _create_valkyrie_arc() -> void:
	## Builds the signature cliffside steel hypercoaster "Valkyrie Arc" sweeping out
	## over Solstice Ridge's sunlit ocean cove with wide-radius banked turns,
	## Peak Lateral G safely under 1.3G, >100 km/h top speed, and >75% Flow & Comfort.
	var raw_pts: Array = [
		# Station along plateau edge (y = 14.8m, heading +X toward cliff)
		{"p": Vector3(-20.0, 14.8, -14.0), "b": 0.0, "t": TrackMeshBuilder.SEG_STATION},
		{"p": Vector3(-4.0, 14.8, -14.0), "b": 0.0, "t": TrackMeshBuilder.SEG_STATION},
		# Chain lift climbing dramatically to 46m summit overlooking the ocean cove
		{"p": Vector3(12.0, 21.5, -14.0), "b": 0.0, "t": TrackMeshBuilder.SEG_CHAIN_LIFT},
		{"p": Vector3(28.0, 34.5, -14.0), "b": 0.0, "t": TrackMeshBuilder.SEG_CHAIN_LIFT},
		{"p": Vector3(43.0, 45.0, -12.0), "b": 4.0, "t": TrackMeshBuilder.SEG_CHAIN_LIFT},
		# Panoramic crest & smooth wide-radius parabolic cliffside plunge over the ocean cove
		{"p": Vector3(58.0, 45.8, -5.0), "b": 10.0, "t": TrackMeshBuilder.SEG_STANDARD},
		{"p": Vector3(71.0, 32.0, 7.0), "b": 16.0, "t": TrackMeshBuilder.SEG_STANDARD},
		{"p": Vector3(78.0, 15.0, 23.0), "b": 24.0, "t": TrackMeshBuilder.SEG_STANDARD},
		# Sweeping banked ocean-skimming valley right above the turquoise waves
		{"p": Vector3(73.0, 8.8, 42.0), "b": 22.0, "t": TrackMeshBuilder.SEG_STANDARD},
		# Soaring airtime camelback hill over the cove
		{"p": Vector3(57.0, 23.5, 56.0), "b": 20.0, "t": TrackMeshBuilder.SEG_STANDARD},
		{"p": Vector3(36.0, 29.0, 61.0), "b": 16.0, "t": TrackMeshBuilder.SEG_STANDARD},
		# Wide-radius high-speed banked ocean turn carving back toward the stone cliffs
		{"p": Vector3(13.0, 17.5, 58.0), "b": 26.0, "t": TrackMeshBuilder.SEG_STANDARD},
		{"p": Vector3(-5.0, 15.8, 45.0), "b": 26.0, "t": TrackMeshBuilder.SEG_STANDARD},
		# Second airtime speed hill climbing back onto Solstice Ridge plateau
		{"p": Vector3(-19.0, 23.2, 27.0), "b": 16.0, "t": TrackMeshBuilder.SEG_STANDARD},
		{"p": Vector3(-31.0, 20.5, 10.0), "b": 16.0, "t": TrackMeshBuilder.SEG_BRAKE_RUN},
		# Wide-radius banked brake run gliding smoothly into the station
		{"p": Vector3(-38.0, 16.0, -4.0), "b": 12.0, "t": TrackMeshBuilder.SEG_BRAKE_RUN},
		{"p": Vector3(-33.0, 14.9, -13.5), "b": 4.0, "t": TrackMeshBuilder.SEG_BRAKE_RUN},
	]

	var nodes: Array = []
	for rp in raw_pts:
		nodes.append({
			"pos": rp["p"],
			"bank_deg": rp["b"],
			"seg_type": rp["t"],
			"launch_g": 1.2,
		})

	var cid: int = _register_coaster("Valkyrie Arc", nodes, true, STATE_OPEN, true, 18.0, 1)
	selected_coaster_id = cid
	# Pre-advance train onto the first drop so frame 1 is immediately dynamic!
	var c: Dictionary = get_coaster(cid)
	if not c.is_empty():
		var trains: Array = c["trains"]
		if not trains.is_empty():
			trains[0]["s"] = 94.0
			trains[0]["speed"] = 24.0
			trains[0]["boarding_timer"] = 0.0
			_seed_sparkline_from_telemetry(c, 94.0)
	coasters_changed.emit()
	coaster_selected.emit(cid)


func _seed_sparkline_from_telemetry(c: Dictionary, current_s: float) -> void:
	## Pre-populates the scrolling G-Force sparkline buffer so frame 1 displays
	## a live curve immediately instead of an empty box.
	var telem: Array = c["telemetry"]
	var curve: Curve3D = c["curve"]
	var total_len: float = curve.get_baked_length()
	if telem.is_empty() or total_len < 10.0:
		return
	var sp_vg := PackedFloat32Array()
	var sp_lg := PackedFloat32Array()
	var count: int = 80
	for i in range(count):
		var back_s: float = fposmod(current_s - float(count - 1 - i) * 1.1, total_len)
		var best_vg: float = 1.0
		var best_lg: float = 0.0
		var best_d: float = 99999.0
		for smp in telem:
			var d: float = absf(float(smp["s"]) - back_s)
			if d < best_d:
				best_d = d
				best_vg = float(smp["vert_g"])
				best_lg = float(smp["lat_g"])
		sp_vg.append(best_vg)
		sp_lg.append(best_lg)
	c["sparkline_vg"] = sp_vg
	c["sparkline_lg"] = sp_lg


func _register_coaster(
	coaster_name: String,
	nodes: Array,
	is_closed: bool,
	ride_state: int,
	use_crimson: bool,
	ticket_price: float,
	train_count: int
) -> int:
	var cid: int = _next_id
	_next_id += 1

	var root := Node3D.new()
	root.name = "Coaster_%d_%s" % [cid, coaster_name.replace(" ", "_")]
	add_child(root)

	var track_holder := Node3D.new()
	track_holder.name = "TrackVisuals"
	root.add_child(track_holder)

	var train_holder := Node3D.new()
	train_holder.name = "Trains"
	root.add_child(train_holder)

	var coaster: Dictionary = {
		"id": cid,
		"name": coaster_name,
		"root": root,
		"track_holder": track_holder,
		"train_holder": train_holder,
		"nodes": nodes,
		"is_closed": is_closed,
		"state": ride_state,
		"use_crimson": use_crimson,
		"ticket_price": ticket_price,
		"train_count": clampi(train_count, 1, 2),
		"curve": Curve3D.new(),
		"node_offsets": PackedFloat32Array(),
		"trains": [],
		"telemetry": [],
		"sparkline_vg": PackedFloat32Array(),
		"sparkline_lg": PackedFloat32Array(),
		"sparkline_accum": 0.0,
		"stats": {
			"top_speed_kmh": 0.0,
			"top_speed_mph": 0.0,
			"max_drop_m": 0.0,
			"airtime_s": 0.0,
			"max_vert_g": 1.0,
			"min_vert_g": 1.0,
			"max_lat_g": 0.0,
			"unsafe": false,
			"track_len_m": 0.0,
			"adrenaline": 72.0,
			"flow": 82.0,
			"comfort": 85.0,
			"motion_strain": 18.0,
		},
		"station_pos": nodes[0]["pos"] if not nodes.is_empty() else Vector3.ZERO,
		"queue_slots": [],
		"rides_completed": 0,
	}

	coasters.append(coaster)
	rebuild_coaster(coaster)
	return cid


func rebuild_coaster(c: Dictionary) -> void:
	var nodes: Array = c["nodes"]
	var is_closed: bool = bool(c["is_closed"])
	var curve: Curve3D = TrackMeshBuilder.build_spline_from_nodes(nodes, is_closed)
	var offsets: PackedFloat32Array = TrackMeshBuilder.compute_node_arc_lengths(curve, nodes.size(), is_closed)

	c["curve"] = curve
	c["node_offsets"] = offsets
	if not nodes.is_empty():
		c["station_pos"] = nodes[0]["pos"]

	TrackMeshBuilder.rebuild_coaster_visuals(
		c["track_holder"],
		curve,
		nodes,
		offsets,
		is_closed,
		_mats,
		_terrain,
		bool(c["use_crimson"]),
		str(c["name"])
	)

	# Build visible stanchion queue corral at the station entrance & populate ordered standing slots
	c["queue_slots"] = _build_station_queue_corral(c["track_holder"], nodes)

	# Simulate full-circuit telemetry for stats and track heatmap
	if is_closed and curve.get_baked_length() > 15.0:
		_simulate_circuit_telemetry(c)
	else:
		c["telemetry"] = []
		c["stats"]["track_len_m"] = curve.get_baked_length()

	TrackMeshBuilder.build_heatmap_mesh(
		c["track_holder"],
		curve,
		nodes,
		offsets,
		is_closed,
		c["telemetry"],
		active_heatmap_mode,
		_mats
	)

	_rebuild_trains(c)


func _rebuild_trains(c: Dictionary) -> void:
	var train_holder: Node3D = c["train_holder"]
	for ch in train_holder.get_children():
		ch.queue_free()
	var trains: Array = []
	c["trains"] = trains

	var curve: Curve3D = c["curve"]
	if curve.get_baked_length() < 10.0:
		return

	var count: int = int(c["train_count"]) if bool(c["is_closed"]) else 1
	var body_col: Color = Color(0.84, 0.14, 0.18) if bool(c["use_crimson"]) else Color(0.14, 0.62, 0.82)
	var accent_col: Color = Color(0.94, 0.78, 0.28) if bool(c["use_crimson"]) else Color(0.92, 0.94, 0.96)
	var total_len: float = curve.get_baked_length()

	for t_idx in range(count):
		var train_vis := CoasterTrain.new()
		train_vis.name = "Train_%d" % t_idx
		train_holder.add_child(train_vis)
		train_vis.build(5, body_col, accent_col, _mats)

		var start_s: float = fposmod(8.0 + float(t_idx) * (total_len * 0.5), total_len) if bool(c["is_closed"]) else 8.0
		var t_data: Dictionary = {
			"visual": train_vis,
			"s": start_s,
			"speed": 0.0,
			"vert_g": 1.0,
			"lat_g": 0.0,
			"fwd_g": 0.0,
			"seg_type": TrackMeshBuilder.SEG_STATION,
			"boarding_timer": 0.0 if t_idx == 0 else 2.5,
			"has_dispatched": false,
		}
		trains.append(t_data)
		train_vis.update_along_curve(curve, c["nodes"], c["node_offsets"], bool(c["is_closed"]), start_s, 0.0, 1.0, 0.016)


func _simulate_circuit_telemetry(c: Dictionary) -> void:
	## Runs a deterministic fast physics pass around the closed circuit to compute
	## per-meter Speed, Vertical G, Lateral G, Airtime, Top Speed, Max Drop, and Safety.
	var curve: Curve3D = c["curve"]
	var nodes: Array = c["nodes"]
	var offsets: PackedFloat32Array = c["node_offsets"]
	var total_len: float = curve.get_baked_length()
	if total_len < 15.0:
		return

	var samples: Array = []
	var s: float = 4.0
	var v: float = 5.5
	var max_v: float = 0.0
	var max_y: float = -999.0
	var min_y: float = 999.0
	var max_vg: float = 1.0
	var min_vg: float = 1.0
	var max_lg: float = 0.0
	var airtime_s: float = 0.0

	var dt_sim: float = 0.08
	var traveled: float = 0.0
	var next_record: float = 0.0
	var iter: int = 0

	while traveled < total_len + 4.0 and iter < 3200:
		iter += 1
		var step_res: Dictionary = _step_physics(curve, nodes, offsets, true, s, v, dt_sim)
		s = float(step_res["s"])
		v = float(step_res["speed"])
		var ds_moved: float = maxf(float(step_res["ds"]), 0.05)
		traveled += ds_moved

		var vg: float = float(step_res["vert_g"])
		var lg: float = float(step_res["lat_g"])
		var pos: Vector3 = step_res["pos"]

		max_v = maxf(max_v, v)
		max_y = maxf(max_y, pos.y)
		min_y = minf(min_y, pos.y)
		max_vg = maxf(max_vg, vg)
		min_vg = minf(min_vg, vg)
		max_lg = maxf(max_lg, absf(lg))
		if vg < 0.35 and v > 6.0:
			airtime_s += dt_sim

		if traveled >= next_record:
			samples.append({
				"s": fposmod(s, total_len),
				"speed_ms": v,
				"vert_g": vg,
				"lat_g": lg,
			})
			next_record += 2.2

	# Sort samples by arc length for clean heatmap strip
	samples.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["s"]) < float(b["s"]))
	c["telemetry"] = samples

	var top_kmh: float = max_v * 3.6
	var top_mph: float = top_kmh * 0.621371
	var max_drop: float = maxf(0.0, max_y - min_y)
	var unsafe: bool = (max_vg > 5.0) or (max_lg > 2.2) or (min_vg < -1.8)

	# Guest Biometric Model derived from true telemetry
	var adrenaline: float = clampf(top_kmh * 0.58 + max_drop * 0.65 + airtime_s * 6.5, 18.0, 99.0)
	var strain: float = clampf(maxf(0.0, max_vg - 3.8) * 18.0 + maxf(0.0, max_lg - 1.15) * 32.0 + (28.0 if unsafe else 0.0), 5.0, 98.0)
	var comfort: float = clampf(96.0 - strain * 0.72, 12.0, 98.0)
	var flow: float = clampf(56.0 + airtime_s * 5.2 + (28.0 if not unsafe else -24.0) - maxf(0.0, max_lg - 1.2) * 18.0, 15.0, 98.0)

	c["stats"] = {
		"top_speed_kmh": top_kmh,
		"top_speed_mph": top_mph,
		"max_drop_m": max_drop,
		"airtime_s": airtime_s,
		"max_vert_g": max_vg,
		"min_vert_g": min_vg,
		"max_lat_g": max_lg,
		"unsafe": unsafe,
		"track_len_m": total_len,
		"adrenaline": adrenaline,
		"flow": flow,
		"comfort": comfort,
		"motion_strain": strain,
	}


func _step_physics(
	curve: Curve3D,
	nodes: Array,
	offsets: PackedFloat32Array,
	is_closed: bool,
	s: float,
	v: float,
	dt: float
) -> Dictionary:
	var total_len: float = curve.get_baked_length()
	var f: Dictionary = TrackMeshBuilder.sample_frame(curve, nodes, offsets, is_closed, s)
	var fwd: Vector3 = f["forward"]
	var up: Vector3 = f["up"]
	var right: Vector3 = f["right"]
	var seg_type: int = int(f["seg_type"])
	var launch_g: float = float(f["launch_g"])

	# Compute smoothed curvature vector dT/ds across car bogie wheelbase
	var h: float = 2.4
	var fwd_prev: Vector3 = TrackMeshBuilder.sample_tangent(curve, is_closed, s - h)
	var fwd_next: Vector3 = TrackMeshBuilder.sample_tangent(curve, is_closed, s + h)
	var dtds: Vector3 = (fwd_next - fwd_prev) / (2.0 * h)

	# Gravity along tangent + rolling friction + quadratic aerodynamic drag
	var a_grav: float = -GRAVITY * fwd.y
	var a_roll: float = -ROLLING_MU * GRAVITY * maxf(0.2, up.y) * signf(v)
	var a_drag: float = -AERO_DRAG * v * absf(v)
	var a_drive: float = 0.0

	if seg_type == TrackMeshBuilder.SEG_CHAIN_LIFT:
		var lift_speed: float = 6.4
		if v < lift_speed:
			a_drive = (lift_speed - v) * 4.5 - a_grav
		else:
			a_drive = 0.0
	elif seg_type == TrackMeshBuilder.SEG_LSM_LAUNCH:
		var target_launch_v: float = clampf(16.0 + launch_g * 14.0, 22.0, 42.0)
		if v < target_launch_v:
			a_drive = launch_g * GRAVITY
	elif seg_type == TrackMeshBuilder.SEG_BRAKE_RUN:
		var brake_target: float = 5.2
		if v > brake_target:
			a_drive = -minf((v - brake_target) * 2.4, 1.35 * GRAVITY)
		elif v < 4.0:
			a_drive = (4.5 - v) * 2.5
	elif seg_type == TrackMeshBuilder.SEG_STATION:
		var station_drive: float = 4.8
		a_drive = (station_drive - v) * 3.0

	var total_a: float = a_grav + a_roll + a_drag + a_drive
	var new_v: float = v + total_a * dt
	# Prevent reverse valley stall on custom coasters with gentle anti-rollback floor
	if new_v < 2.2 and seg_type != TrackMeshBuilder.SEG_STATION:
		new_v = 2.2
	new_v = clampf(new_v, 0.0, 52.0)

	var ds: float = new_v * dt
	var new_s: float = fposmod(s + ds, total_len) if is_closed else clampf(s + ds, 0.0, total_len)

	# Real-time G-Force Vector in world space (calibrated to park architectural scale)
	var a_cent: Vector3 = dtds * (new_v * new_v) * 0.55
	var felt_vec: Vector3 = a_cent + Vector3(0.0, GRAVITY, 0.0)
	var vert_g: float = clampf(felt_vec.dot(up) / GRAVITY, -2.5, 6.8)
	var lat_g: float = clampf(felt_vec.dot(right) / GRAVITY, -3.5, 3.5)
	var fwd_g: float = clampf(a_drive / GRAVITY, -2.5, 2.5)

	return {
		"s": new_s,
		"speed": new_v,
		"ds": ds,
		"pos": f["pos"],
		"vert_g": vert_g,
		"lat_g": lat_g,
		"fwd_g": fwd_g,
		"seg_type": seg_type,
	}


func tick_simulation(dt: float, sim_speed: float) -> void:
	var eff_dt: float = dt * sim_speed
	if eff_dt <= 0.0:
		return

	# Sub-step physics for numerical stability even at 3x simulation speed
	var sub_steps: int = 2 if sim_speed <= 1.5 else 4
	var sub_dt: float = eff_dt / float(sub_steps)

	for c in coasters:
		var is_closed: bool = bool(c["is_closed"])
		var state: int = int(c["state"])
		var curve: Curve3D = c["curve"]
		var trains: Array = c["trains"]
		if not is_closed or state == STATE_CLOSED or trains.is_empty():
			for t_data in trains:
				t_data["speed"] = 0.0
				t_data["vert_g"] = 1.0
				t_data["lat_g"] = 0.0
				t_data["fwd_g"] = 0.0
			continue

		for t_data in trains:
			if float(t_data["boarding_timer"]) > 0.0:
				t_data["boarding_timer"] = maxf(0.0, float(t_data["boarding_timer"]) - eff_dt)
				t_data["speed"] = 0.0
				t_data["vert_g"] = 1.0
				t_data["lat_g"] = 0.0
				t_data["fwd_g"] = 0.0
				continue

			var prev_seg: int = int(t_data["seg_type"])
			for _k in range(sub_steps):
				var res: Dictionary = _step_physics(
					curve, c["nodes"], c["node_offsets"], true,
					float(t_data["s"]), float(t_data["speed"]), sub_dt
				)
				t_data["s"] = float(res["s"])
				t_data["speed"] = float(res["speed"])
				t_data["vert_g"] = float(res["vert_g"])
				t_data["lat_g"] = float(res["lat_g"])
				t_data["fwd_g"] = float(res["fwd_g"])
				t_data["seg_type"] = int(res["seg_type"])

			# Station boarding pause when re-entering station from brake run
			if prev_seg != TrackMeshBuilder.SEG_STATION and int(t_data["seg_type"]) == TrackMeshBuilder.SEG_STATION:
				t_data["boarding_timer"] = 2.4
				c["rides_completed"] = int(c["rides_completed"]) + 1

			var vis: CoasterTrain = t_data["visual"]
			vis.update_along_curve(
				curve, c["nodes"], c["node_offsets"], true,
				float(t_data["s"]), float(t_data["speed"]), float(t_data["vert_g"]), eff_dt
			)

		# Record steady scrolling G-force telemetry at ~10 Hz (~11s visible history)
		var accum: float = float(c.get("sparkline_accum", 0.0)) + eff_dt
		if accum >= 0.10:
			accum = fposmod(accum, 0.10)
			var lead_t: Dictionary = trains[0]
			var sp_vg: PackedFloat32Array = c["sparkline_vg"]
			var sp_lg: PackedFloat32Array = c["sparkline_lg"]
			sp_vg.append(float(lead_t["vert_g"]))
			sp_lg.append(float(lead_t["lat_g"]))
			while sp_vg.size() > 110:
				sp_vg.remove_at(0)
				sp_lg.remove_at(0)
			c["sparkline_vg"] = sp_vg
			c["sparkline_lg"] = sp_lg
		c["sparkline_accum"] = accum


func set_heatmap_mode(mode: int) -> void:
	active_heatmap_mode = mode
	for c in coasters:
		TrackMeshBuilder.build_heatmap_mesh(
			c["track_holder"],
			c["curve"],
			c["nodes"],
			c["node_offsets"],
			bool(c["is_closed"]),
			c["telemetry"],
			active_heatmap_mode,
			_mats
		)


func get_coaster(cid: int) -> Dictionary:
	for c in coasters:
		if int(c["id"]) == cid:
			return c
	return {}


func get_selected_coaster() -> Dictionary:
	if selected_coaster_id >= 0:
		var c: Dictionary = get_coaster(selected_coaster_id)
		if not c.is_empty():
			return c
	if not coasters.is_empty():
		selected_coaster_id = int(coasters[0]["id"])
		return coasters[0]
	return {}


func select_coaster(cid: int) -> void:
	selected_coaster_id = cid
	coaster_selected.emit(cid)


func set_coaster_state(cid: int, new_state: int) -> void:
	var c: Dictionary = get_coaster(cid)
	if c.is_empty():
		return
	if not bool(c["is_closed"]) and new_state != STATE_CLOSED:
		return
	c["state"] = new_state
	coasters_changed.emit()


func set_coaster_ticket_price(cid: int, price: float) -> void:
	var c: Dictionary = get_coaster(cid)
	if not c.is_empty():
		c["ticket_price"] = clampf(price, 2.0, 45.0)


func set_coaster_train_count(cid: int, count: int) -> void:
	var c: Dictionary = get_coaster(cid)
	if not c.is_empty():
		c["train_count"] = clampi(count, 1, 2)
		_rebuild_trains(c)
		coasters_changed.emit()


# ==============================================================================
# 3D COASTER BUILDER MODE
# ==============================================================================

func start_new_coaster_placement() -> void:
	is_building = true
	placing_new_station = true
	building_coaster_id = -1
	builder_seg_type = TrackMeshBuilder.SEG_CHAIN_LIFT
	builder_length = 14.0
	builder_pitch_deg = 20.0
	builder_turn_deg = 0.0
	builder_bank_deg = 0.0
	builder_preset = PRESET_NONE
	_undo_batch_sizes.clear()
	_ghost_mesh_inst.visible = true
	builder_state_changed.emit(true)


func cancel_building() -> void:
	is_building = false
	placing_new_station = false
	building_coaster_id = -1
	builder_preset = PRESET_NONE
	_undo_batch_sizes.clear()
	_ghost_mesh_inst.visible = false
	builder_state_changed.emit(false)


func set_builder_preset(preset_id: String) -> void:
	if builder_preset == preset_id:
		builder_preset = PRESET_NONE
	else:
		builder_preset = preset_id
	update_segment_ghost()
	builder_state_changed.emit(is_building)


func get_preset_cost() -> float:
	match builder_preset:
		PRESET_VERTICAL_LOOP:
			return 1850.0
		PRESET_CORKSCREW:
			return 1650.0
		PRESET_ZERO_G_ROLL:
			return 1750.0
		PRESET_BANKED_HELIX:
			return 1550.0
		_:
			return 320.0


func get_preset_display_name(preset_id: String) -> String:
	match preset_id:
		PRESET_VERTICAL_LOOP:
			return "Vertical Loop"
		PRESET_CORKSCREW:
			return "Corkscrew"
		PRESET_ZERO_G_ROLL:
			return "Zero-G Roll"
		PRESET_BANKED_HELIX:
			return "Banked Helix"
		_:
			return "Track Segment"


func update_station_ghost(world_pos: Vector3) -> void:
	if not is_building or not placing_new_station:
		return
	var gy: float = _terrain.get_terrain_height(world_pos.x, world_pos.z)
	var valid: bool = _terrain.is_on_buildable_plateau(world_pos.x, world_pos.z)
	var box := BoxMesh.new()
	box.size = Vector3(4.5, 2.2, 16.0)
	_ghost_mesh_inst.mesh = box
	_ghost_mesh_inst.material_override = _mats.ghost_valid_mat if valid else _mats.ghost_invalid_mat
	_ghost_mesh_inst.transform = Transform3D(Basis.IDENTITY, Vector3(world_pos.x, gy + 2.8, world_pos.z))
	_ghost_mesh_inst.visible = true


func place_station_at(world_pos: Vector3) -> bool:
	if not is_building or not placing_new_station:
		return false
	if not _terrain.is_on_buildable_plateau(world_pos.x, world_pos.z):
		return false
	var gy: float = _terrain.get_terrain_height(world_pos.x, world_pos.z)
	var p0 := Vector3(world_pos.x, gy + 2.8, world_pos.z)
	var p1 := p0 + Vector3(0.0, 0.0, -14.0)
	var nodes: Array = [
		{"pos": p0, "bank_deg": 0.0, "seg_type": TrackMeshBuilder.SEG_STATION, "launch_g": builder_launch_g},
		{"pos": p1, "bank_deg": 0.0, "seg_type": TrackMeshBuilder.SEG_STATION, "launch_g": builder_launch_g},
	]
	var cname: String = "Apex Custom #%d" % coasters.size()
	var cid: int = _register_coaster(cname, nodes, false, STATE_CLOSED, false, 14.0, 1)
	placing_new_station = false
	building_coaster_id = cid
	selected_coaster_id = cid
	builder_preset = PRESET_NONE
	_undo_batch_sizes.clear()
	update_segment_ghost()
	coasters_changed.emit()
	coaster_selected.emit(cid)
	builder_state_changed.emit(true)
	return true


func _get_track_end_basis(c: Dictionary) -> Dictionary:
	var nodes: Array = c["nodes"]
	var last_pos: Vector3 = nodes[nodes.size() - 1]["pos"]
	var prev_pos: Vector3 = nodes[nodes.size() - 2]["pos"]
	var dir_xz := Vector3(last_pos.x - prev_pos.x, 0.0, last_pos.z - prev_pos.z)
	if dir_xz.length_squared() < 0.001:
		dir_xz = Vector3.FORWARD
	else:
		dir_xz = dir_xz.normalized()
	var right_xz: Vector3 = dir_xz.cross(Vector3.UP).normalized()
	return {"pos": last_pos, "fwd": dir_xz, "right": right_xz}


func _compute_next_builder_node(c: Dictionary) -> Dictionary:
	var end_b: Dictionary = _get_track_end_basis(c)
	var last_pos: Vector3 = end_b["pos"]
	var dir_xz: Vector3 = end_b["fwd"]

	var yaw_rad: float = deg_to_rad(builder_turn_deg)
	var pitch_rad: float = deg_to_rad(builder_pitch_deg)
	var turned: Vector3 = dir_xz.rotated(Vector3.UP, -yaw_rad).normalized()
	var step_vec: Vector3 = (turned * cos(pitch_rad) + Vector3.UP * sin(pitch_rad)) * builder_length
	var next_pos: Vector3 = last_pos + step_vec

	# Keep comfortably above terrain / ocean
	var min_y: float = maxf(_terrain.get_terrain_height(next_pos.x, next_pos.z) + 2.5, 4.0)
	next_pos.y = maxf(next_pos.y, min_y)

	# Auto-Bank to Minimize Lateral G: compute banking proportional to turn angle
	var bank: float = builder_bank_deg
	if builder_auto_bank:
		bank = clampf(builder_turn_deg * 1.45, -72.0, 72.0)

	return {
		"pos": next_pos,
		"bank_deg": bank,
		"seg_type": builder_seg_type,
		"launch_g": builder_launch_g,
	}


func _compute_preset_nodes(c: Dictionary, preset_id: String) -> Array:
	## Generates smooth auto-banked / gimbal-lock-free Curve3D control nodes for
	## preset special track elements extending cleanly from the current track end.
	var end_b: Dictionary = _get_track_end_basis(c)
	var p0: Vector3 = end_b["pos"]
	var fwd: Vector3 = end_b["fwd"]
	var right: Vector3 = end_b["right"]
	var up := Vector3.UP
	var result: Array = []

	if preset_id == PRESET_VERTICAL_LOOP:
		# Classic teardrop clothoid Vertical Loop (21m tall, 3.8m smooth lateral clearance)
		var steps: int = 8
		var r_x: float = 8.6
		var r_y: float = 10.5
		var lat_shift: float = 3.8
		for k in range(1, steps + 1):
			var t: float = float(k) / float(steps)
			var theta: float = t * TAU
			var st: float = t * t * (3.0 - 2.0 * t)
			var teardrop: float = 1.0 - 0.22 * sin(theta * 0.5)
			var fwd_off: float = 5.5 + r_x * sin(theta) * teardrop + t * 5.0
			var y_off: float = r_y * (1.0 - cos(theta))
			var lat_off: float = lat_shift * st
			var pos: Vector3 = p0 + fwd * fwd_off + up * y_off + right * lat_off
			pos.y = maxf(pos.y, maxf(_terrain.get_terrain_height(pos.x, pos.z) + 2.6, 4.0))
			var up_v: Vector3 = (up * cos(theta) - fwd * sin(theta)).normalized()
			result.append({
				"pos": pos,
				"bank_deg": 0.0,
				"up_vec": up_v,
				"seg_type": TrackMeshBuilder.SEG_STANDARD,
				"launch_g": builder_launch_g,
			})
		# Clean straight exit tangent
		var exit_pos: Vector3 = p0 + fwd * 18.5 + right * lat_shift
		exit_pos.y = maxf(p0.y, maxf(_terrain.get_terrain_height(exit_pos.x, exit_pos.z) + 2.6, 4.0))
		result.append({
			"pos": exit_pos,
			"bank_deg": 0.0,
			"seg_type": TrackMeshBuilder.SEG_STANDARD,
			"launch_g": builder_launch_g,
		})

	elif preset_id == PRESET_CORKSCREW:
		# Sweeping helical 360-degree Corkscrew inversion
		var steps: int = 8
		var length_m: float = 34.0
		var rad: float = 5.2
		for k in range(1, steps + 1):
			var t: float = float(k) / float(steps)
			var theta: float = t * TAU
			var fwd_off: float = t * length_m
			var y_off: float = rad * (1.0 - cos(theta))
			var lat_off: float = rad * sin(theta)
			var pos: Vector3 = p0 + fwd * fwd_off + up * y_off + right * lat_off
			pos.y = maxf(pos.y, maxf(_terrain.get_terrain_height(pos.x, pos.z) + 2.6, 4.0))
			var up_v: Vector3 = (up * cos(theta) - right * sin(theta)).normalized()
			var nd: Dictionary = {
				"pos": pos,
				"bank_deg": 0.0,
				"seg_type": TrackMeshBuilder.SEG_STANDARD,
				"launch_g": builder_launch_g,
			}
			if k < steps:
				nd["up_vec"] = up_v
			result.append(nd)

	elif preset_id == PRESET_ZERO_G_ROLL:
		# Weightless parabolic airtime hill with continuous 360-degree heartline roll
		var steps: int = 8
		var length_m: float = 40.0
		var apex_h: float = 10.5
		for k in range(1, steps + 1):
			var t: float = float(k) / float(steps)
			var phi: float = t * TAU
			var fwd_off: float = t * length_m
			var y_off: float = apex_h * sin(t * PI)
			var lat_off: float = sin(phi) * 0.65
			var pos: Vector3 = p0 + fwd * fwd_off + up * y_off + right * lat_off
			pos.y = maxf(pos.y, maxf(_terrain.get_terrain_height(pos.x, pos.z) + 2.6, 4.0))
			var up_v: Vector3 = (up * cos(phi) + right * sin(phi)).normalized()
			var nd: Dictionary = {
				"pos": pos,
				"bank_deg": 0.0,
				"seg_type": TrackMeshBuilder.SEG_STANDARD,
				"launch_g": builder_launch_g,
			}
			if k < steps:
				nd["up_vec"] = up_v
			result.append(nd)

	elif preset_id == PRESET_BANKED_HELIX:
		# Smooth 360-degree auto-banked high-speed helix (descends if high, climbs if low)
		var steps: int = 8
		var rad: float = 13.5
		var center: Vector3 = p0 + right * rad
		var ground_h: float = _terrain.get_terrain_height(center.x, center.z)
		var y_delta: float = -7.5 if p0.y > ground_h + 11.5 else 7.5
		for k in range(1, steps + 1):
			var t: float = float(k) / float(steps)
			var theta: float = t * TAU
			var pos: Vector3 = center - right * (rad * cos(theta)) + fwd * (rad * sin(theta)) + up * (y_delta * t)
			pos.y = maxf(pos.y, maxf(_terrain.get_terrain_height(pos.x, pos.z) + 2.8, 4.0))
			# Smooth inward auto-banking peaking at 56 degrees through the helix
			var bank: float = lerpf(16.0, 56.0, sin(t * PI)) if k < steps else 8.0
			result.append({
				"pos": pos,
				"bank_deg": bank,
				"seg_type": TrackMeshBuilder.SEG_STANDARD,
				"launch_g": builder_launch_g,
			})

	return result


func update_segment_ghost() -> void:
	if not is_building or placing_new_station:
		return
	var c: Dictionary = get_coaster(building_coaster_id)
	if c.is_empty():
		_ghost_mesh_inst.visible = false
		return

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	if builder_preset != PRESET_NONE:
		var preset_nodes: Array = _compute_preset_nodes(c, builder_preset)
		if preset_nodes.is_empty():
			_ghost_mesh_inst.visible = false
			return
		# Build continuous spline preview starting from the last 2 track nodes for tangent continuity
		var existing: Array = c["nodes"]
		var preview_nodes: Array = []
		if existing.size() >= 2:
			preview_nodes.append(existing[existing.size() - 2])
		preview_nodes.append(existing[existing.size() - 1])
		var start_idx: int = preview_nodes.size() - 1
		for pnd in preset_nodes:
			preview_nodes.append(pnd)

		var p_curve: Curve3D = TrackMeshBuilder.build_spline_from_nodes(preview_nodes, false)
		var p_offsets: PackedFloat32Array = TrackMeshBuilder.compute_node_arc_lengths(p_curve, preview_nodes.size(), false)
		var total_len: float = p_curve.get_baked_length()
		var s_start: float = p_offsets[start_idx] if start_idx < p_offsets.size() else 0.0
		var s: float = s_start
		var step: float = 1.6
		var prev_f: Dictionary = TrackMeshBuilder.sample_frame(p_curve, preview_nodes, p_offsets, false, s)
		while s < total_len:
			s = minf(s + step, total_len)
			var cur_f: Dictionary = TrackMeshBuilder.sample_frame(p_curve, preview_nodes, p_offsets, false, s)
			TrackMeshBuilder._extrude_box_segment(
				st,
				prev_f["pos"], prev_f["right"], prev_f["up"],
				cur_f["pos"], cur_f["right"], cur_f["up"],
				0.72, 0.24
			)
			prev_f = cur_f
	else:
		var next_nd: Dictionary = _compute_next_builder_node(c)
		var p0: Vector3 = c["nodes"][c["nodes"].size() - 1]["pos"]
		var p1: Vector3 = next_nd["pos"]
		var fwd: Vector3 = (p1 - p0).normalized()
		var right: Vector3 = fwd.cross(Vector3.UP)
		if right.length_squared() < 0.001:
			right = Vector3.RIGHT
		else:
			right = right.normalized()
		var up: Vector3 = right.cross(fwd).normalized()
		var bank_r: float = deg_to_rad(float(next_nd["bank_deg"]))
		var r1: Vector3 = (right * cos(bank_r) - up * sin(bank_r)).normalized()
		var u1: Vector3 = r1.cross(fwd).normalized()
		TrackMeshBuilder._extrude_box_segment(st, p0, right, up, p1, r1, u1, 0.72, 0.28)

	st.generate_normals()
	_ghost_mesh_inst.mesh = st.commit()
	_ghost_mesh_inst.transform = Transform3D.IDENTITY
	_ghost_mesh_inst.material_override = _mats.ghost_valid_mat
	_ghost_mesh_inst.visible = true


func place_next_segment() -> bool:
	if not is_building or placing_new_station:
		return false
	var c: Dictionary = get_coaster(building_coaster_id)
	if c.is_empty():
		return false

	if builder_preset != PRESET_NONE:
		var preset_nodes: Array = _compute_preset_nodes(c, builder_preset)
		if preset_nodes.is_empty():
			return false
		for pnd in preset_nodes:
			c["nodes"].append(pnd)
		_undo_batch_sizes.append(preset_nodes.size())
		builder_preset = PRESET_NONE
		rebuild_coaster(c)
		update_segment_ghost()
		coasters_changed.emit()
		builder_state_changed.emit(true)
		return true

	var next_nd: Dictionary = _compute_next_builder_node(c)
	c["nodes"].append(next_nd)
	_undo_batch_sizes.append(1)
	rebuild_coaster(c)
	update_segment_ghost()
	coasters_changed.emit()
	return true


func undo_last_segment() -> bool:
	if not is_building or placing_new_station:
		return false
	var c: Dictionary = get_coaster(building_coaster_id)
	if c.is_empty():
		return false
	var nodes: Array = c["nodes"]
	if nodes.size() <= 2:
		return false
	var pop_count: int = _undo_batch_sizes.pop_back() if not _undo_batch_sizes.is_empty() else 1
	pop_count = mini(pop_count, nodes.size() - 2)
	for _i in range(pop_count):
		nodes.pop_back()
	rebuild_coaster(c)
	update_segment_ghost()
	coasters_changed.emit()
	return true


func auto_complete_circuit() -> bool:
	if not is_building or placing_new_station:
		return false
	var c: Dictionary = get_coaster(building_coaster_id)
	if c.is_empty():
		return false
	var nodes: Array = c["nodes"]
	if nodes.size() < 4:
		return false

	# Smoothly insert 2 closing brake-run approach points back into the station entry
	var p_start: Vector3 = nodes[0]["pos"]
	var p_station_dir: Vector3 = (nodes[1]["pos"] - nodes[0]["pos"]).normalized()
	var p_approach: Vector3 = p_start - p_station_dir * 12.0
	p_approach.y = maxf(p_start.y + 0.6, _terrain.get_terrain_height(p_approach.x, p_approach.z) + 2.6)

	var p_last: Vector3 = nodes[nodes.size() - 1]["pos"]
	var p_mid: Vector3 = p_last.lerp(p_approach, 0.5)
	p_mid.y = maxf(p_mid.y, _terrain.get_terrain_height(p_mid.x, p_mid.z) + 3.0)

	if p_last.distance_to(p_approach) > 16.0:
		nodes.append({"pos": p_mid, "bank_deg": 10.0, "seg_type": TrackMeshBuilder.SEG_STANDARD, "launch_g": 1.0})
	nodes.append({"pos": p_approach, "bank_deg": 0.0, "seg_type": TrackMeshBuilder.SEG_BRAKE_RUN, "launch_g": 1.0})

	c["is_closed"] = true
	c["state"] = STATE_OPEN
	rebuild_coaster(c)
	cancel_building()
	coasters_changed.emit()
	coaster_selected.emit(int(c["id"]))
	return true


func get_lead_train_pov_anchor(cid: int) -> Marker3D:
	var c: Dictionary = get_coaster(cid)
	if c.is_empty():
		return null
	var trains: Array = c["trains"]
	if trains.is_empty():
		return null
	var vis: CoasterTrain = trains[0]["visual"]
	return vis.pov_anchor


func get_lead_train_live_telemetry(cid: int) -> Dictionary:
	var c: Dictionary = get_coaster(cid)
	if c.is_empty():
		return {}
	var trains: Array = c["trains"]
	if trains.is_empty():
		return {}
	var t_data: Dictionary = trains[0]
	var vis: CoasterTrain = t_data["visual"]
	var pos: Vector3 = vis.lead_car.global_position if (vis != null and vis.lead_car != null and vis.lead_car.is_inside_tree()) else Vector3.ZERO
	return {
		"speed_ms": float(t_data["speed"]),
		"speed_kmh": float(t_data["speed"]) * 3.6,
		"speed_mph": float(t_data["speed"]) * 2.23694,
		"vert_g": float(t_data["vert_g"]),
		"lat_g": float(t_data["lat_g"]),
		"fwd_g": float(t_data["fwd_g"]),
		"height_m": maxf(0.0, pos.y),
		"seg_type": int(t_data["seg_type"]),
		"pos": pos,
		"is_moving": bool(c["is_closed"]) and int(c["state"]) != STATE_CLOSED and float(t_data["boarding_timer"]) <= 0.0,
	}


func set_pov_coaster(cid: int, in_pov: bool) -> void:
	## Hides front-car riders on the active POV coaster so Front-Row POV never clips,
	## while keeping full-train passengers visible on all other coasters and drone/follow views.
	for c in coasters:
		var is_target: bool = in_pov and int(c["id"]) == cid
		for t_data in c["trains"]:
			var vis: CoasterTrain = t_data["visual"]
			if vis != null and is_instance_valid(vis):
				vis.set_pov_mode(is_target)


func _build_station_queue_corral(parent: Node3D, nodes: Array) -> Array[Vector3]:
	## Builds a sleek visible stanchion queue line with brushed-steel posts, crimson retractable
	## belts, and an architectural queue entrance arch beside the coaster station, returning
	## ordered world-space standing slots so guests visibly queue up during rush surges.
	var slots: Array[Vector3] = []
	if nodes.size() < 2 or _terrain == null:
		return slots

	var p0: Vector3 = nodes[0]["pos"]
	var p1: Vector3 = nodes[1]["pos"]
	var fwd := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
	if fwd.length_squared() < 0.001:
		fwd = Vector3.RIGHT
	else:
		fwd = fwd.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()

	# Place queue corral on the promenade-facing (+right) side of the station
	var mid_st: Vector3 = p0.lerp(p1, 0.5)
	var base_xz: Vector3 = mid_st + right * 5.2
	var gy: float = _terrain.get_terrain_height(base_xz.x, base_xz.z)
	var corral_origin := Vector3(base_xz.x, gy + 0.08, base_xz.z)

	var q_root := Node3D.new()
	q_root.name = "StationQueueCorral"
	q_root.position = corral_origin
	q_root.basis = Basis(right, Vector3.UP, -fwd).orthonormalized()
	parent.add_child(q_root)

	# Switchback stanchion rails (2 lanes x 5 posts)
	var st_posts := SurfaceTool.new()
	st_posts.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_ropes := SurfaceTool.new()
	st_ropes.begin(Mesh.PRIMITIVE_TRIANGLES)

	var lane_x: Array[float] = [-1.4, 0.0, 1.4]
	var lane_z: Array[float] = [-3.6, -1.8, 0.0, 1.8, 3.6]
	for lx in lane_x:
		for iz in range(lane_z.size()):
			var lz: float = lane_z[iz]
			var post_b := Vector3(lx, 0.0, lz)
			var post_t := Vector3(lx, 1.02, lz)
			TrackMeshBuilder._add_vertical_column(st_posts, post_b, post_t, 0.045, 6)
			TrackMeshBuilder._add_box_prism(st_posts, Vector3(lx, 0.03, lz), Vector3.RIGHT, Vector3.UP, Vector3.FORWARD, Vector3(0.24, 0.06, 0.24))
			if iz < lane_z.size() - 1:
				var next_z: float = lane_z[iz + 1]
				# Leave turnback openings at alternating ends for a realistic switchback queue
				var skip_end: bool = (lx == 0.0 and iz == 0)
				if not skip_end:
					var r_a := Vector3(lx, 0.84, lz)
					var r_b := Vector3(lx, 0.84, next_z)
					TrackMeshBuilder._add_vertical_column(st_ropes, r_a, r_b, 0.026, 5)

	# Back cap closing the switchback
	TrackMeshBuilder._add_vertical_column(st_ropes, Vector3(-1.4, 0.84, -3.6), Vector3(1.4, 0.84, -3.6), 0.026, 5)

	TrackMeshBuilder._commit_mesh(q_root, "QueueStanchionPosts", st_posts, _mats.arch_dark_steel, false)
	TrackMeshBuilder._commit_mesh(q_root, "QueueStanchionRopes", st_ropes, _mats.stanchion_rope_mat, false)

	# Sleek Queue Entrance Portal Arch at z = +3.6
	for sx in [-0.7, 0.7]:
		var pillar := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.14, 2.55, 0.14)
		pillar.mesh = pm
		pillar.material_override = _mats.arch_dark_steel
		pillar.position = Vector3(sx + 0.7, 1.28, 3.6)
		q_root.add_child(pillar)

	var header := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(1.64, 0.34, 0.22)
	header.mesh = hm
	header.material_override = _mats.arch_dark_steel
	header.position = Vector3(0.7, 2.62, 3.6)
	q_root.add_child(header)

	var led_bar := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(1.52, 0.07, 0.24)
	led_bar.mesh = lb
	led_bar.material_override = _mats.track_led_mat
	led_bar.position = Vector3(0.7, 2.44, 3.6)
	q_root.add_child(led_bar)

	var qlbl := Label3D.new()
	qlbl.text = "QUEUE"
	qlbl.font_size = 24
	qlbl.outline_size = 6
	qlbl.modulate = Color(0.32, 0.94, 1.0)
	qlbl.position = Vector3(0.7, 2.62, 3.74)
	q_root.add_child(qlbl)

	# Compute 10 ordered world-space standing positions winding through the 2 switchback lanes
	var local_slots: Array[Vector3] = [
		Vector3(-0.7, 0.0, -2.9),
		Vector3(-0.7, 0.0, -1.6),
		Vector3(-0.7, 0.0, -0.3),
		Vector3(-0.7, 0.0, 1.0),
		Vector3(-0.7, 0.0, 2.3),
		Vector3(0.7, 0.0, -2.6),
		Vector3(0.7, 0.0, -1.3),
		Vector3(0.7, 0.0, 0.0),
		Vector3(0.7, 0.0, 1.3),
		Vector3(0.7, 0.0, 2.6),
	]
	var q_xform := Transform3D(q_root.basis, corral_origin)
	for ls in local_slots:
		var wp: Vector3 = q_xform * ls
		wp.y = _terrain.get_terrain_height(wp.x, wp.z) + 0.1
		slots.append(wp)
	return slots


func serialize_coasters() -> Dictionary:
	## Serializes all coasters (Valkyrie Arc + custom coasters with special elements) to JSON-safe Dictionary.
	var list: Array = []
	var sel_idx: int = 0
	for i in range(coasters.size()):
		var c: Dictionary = coasters[i]
		if int(c["id"]) == selected_coaster_id:
			sel_idx = i
		var ser_nodes: Array = []
		for nd in c["nodes"]:
			var p: Vector3 = nd["pos"]
			var entry: Dictionary = {
				"x": snappedf(p.x, 0.01),
				"y": snappedf(p.y, 0.01),
				"z": snappedf(p.z, 0.01),
				"b": snappedf(float(nd.get("bank_deg", 0.0)), 0.1),
				"t": int(nd.get("seg_type", TrackMeshBuilder.SEG_STANDARD)),
				"lg": snappedf(float(nd.get("launch_g", 1.2)), 0.05),
			}
			if nd.has("up_vec"):
				var uv: Vector3 = nd["up_vec"]
				entry["uv"] = [snappedf(uv.x, 0.001), snappedf(uv.y, 0.001), snappedf(uv.z, 0.001)]
			ser_nodes.append(entry)
		list.append({
			"name": str(c["name"]),
			"is_closed": bool(c["is_closed"]),
			"state": int(c["state"]),
			"use_crimson": bool(c["use_crimson"]),
			"ticket_price": float(c["ticket_price"]),
			"train_count": int(c["train_count"]),
			"nodes": ser_nodes,
		})
	return {
		"selected_index": sel_idx,
		"list": list,
	}


func load_serialized_coasters(data: Dictionary) -> void:
	## Rebuilds all coasters cleanly from saved park data.
	if is_building:
		cancel_building()

	for c in coasters:
		var root: Node3D = c.get("root")
		if root != null and is_instance_valid(root):
			root.queue_free()
	coasters.clear()
	_next_id = 1
	selected_coaster_id = -1

	var raw_list: Variant = data.get("list", [])
	if not (raw_list is Array) or (raw_list as Array).is_empty():
		_create_valkyrie_arc()
		return

	var arr: Array = raw_list
	for entry in arr:
		if not (entry is Dictionary):
			continue
		var d: Dictionary = entry
		var raw_nodes: Variant = d.get("nodes", [])
		if not (raw_nodes is Array) or (raw_nodes as Array).size() < 2:
			continue
		var nodes: Array = []
		for rn in raw_nodes:
			if not (rn is Dictionary):
				continue
			var nd_d: Dictionary = rn
			var px: float = float(nd_d.get("x", 0.0))
			var py: float = float(nd_d.get("y", 14.8))
			var pz: float = float(nd_d.get("z", 0.0))
			if is_nan(px) or is_inf(px) or is_nan(py) or is_inf(py) or is_nan(pz) or is_inf(pz):
				continue
			var node_dict: Dictionary = {
				"pos": Vector3(px, py, pz),
				"bank_deg": float(nd_d.get("b", 0.0)),
				"seg_type": int(nd_d.get("t", TrackMeshBuilder.SEG_STANDARD)),
				"launch_g": float(nd_d.get("lg", 1.2)),
			}
			var uv_raw: Variant = nd_d.get("uv", null)
			if uv_raw is Array and (uv_raw as Array).size() == 3:
				var uva: Array = uv_raw
				var uv := Vector3(float(uva[0]), float(uva[1]), float(uva[2]))
				if uv.length_squared() > 0.01:
					node_dict["up_vec"] = uv.normalized()
			nodes.append(node_dict)

		if nodes.size() >= 2:
			var cid: int = _register_coaster(
				str(d.get("name", "Apex Coaster")),
				nodes,
				bool(d.get("is_closed", false)),
				int(d.get("state", STATE_CLOSED)),
				bool(d.get("use_crimson", false)),
				float(d.get("ticket_price", 16.0)),
				int(d.get("train_count", 1))
			)
			var c_obj: Dictionary = get_coaster(cid)
			if not c_obj.is_empty() and bool(c_obj["is_closed"]):
				_seed_sparkline_from_telemetry(c_obj, 40.0)

	if coasters.is_empty():
		_create_valkyrie_arc()
		return

	var sel_idx: int = clampi(int(data.get("selected_index", 0)), 0, coasters.size() - 1)
	selected_coaster_id = int(coasters[sel_idx]["id"])
	coasters_changed.emit()
	coaster_selected.emit(selected_coaster_id)
