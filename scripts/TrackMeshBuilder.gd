class_name TrackMeshBuilder
extends RefCounted

## Procedurally generates photorealistic 3D roller coaster track geometry from a Curve3D
## and per-control-point metadata (banking angle, segment type):
## - Twin tubular running rails (brushed steel)
## - Heavy central box-beam spine (powder-coated crimson or titanium)
## - Cross-ties at fixed arc-length intervals
## - Steel catwalk stairs & safety handrails on chain-lift sections
## - Sleek alpine-coastal steel-and-glass station with slatted timber soffit, warm LED eaves,
##   glowing minimalist signage, and metal queue stanchions
## - Glowing warm + cyan track LED trim along the spine
## - Matte-charcoal metallic steel tubular support columns with bolted base flanges,
##   stepped concrete footers, steel collar brackets, and diagonal cliff cross-bracing
## - Live vertex-colored Telemetry Heatmap overlay (Speed, Vertical G, Lateral G, Airtime)

const SEG_STANDARD: int = 0
const SEG_CHAIN_LIFT: int = 1
const SEG_LSM_LAUNCH: int = 2
const SEG_STATION: int = 3
const SEG_BRAKE_RUN: int = 4

const HEATMAP_NONE: int = 0
const HEATMAP_SPEED: int = 1
const HEATMAP_VERTICAL_G: int = 2
const HEATMAP_LATERAL_G: int = 3
const HEATMAP_AIRTIME: int = 4

const RAIL_GAUGE: float = 1.24
const RAIL_RADIUS: float = 0.095
const SPINE_OFFSET_Y: float = -0.46
const SPINE_HALF_W: float = 0.24
const SPINE_HALF_H: float = 0.20


static func build_spline_from_nodes(nodes: Array, is_closed: bool) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 0.5
	var count: int = nodes.size()
	if count < 2:
		return curve

	var pts: Array[Vector3] = []
	for nd in nodes:
		pts.append(nd["pos"])

	for i in range(count):
		var p_curr: Vector3 = pts[i]
		var p_prev: Vector3
		var p_next: Vector3
		if is_closed:
			p_prev = pts[(i - 1 + count) % count]
			p_next = pts[(i + 1) % count]
		else:
			p_prev = pts[maxi(i - 1, 0)]
			p_next = pts[mini(i + 1, count - 1)]

		# Catmull-Rom smooth tangent scaled by local chord lengths to prevent loops/kinks
		var d_prev: float = p_curr.distance_to(p_prev)
		var d_next: float = p_curr.distance_to(p_next)
		var tangent: Vector3 = (p_next - p_prev)
		if tangent.length_squared() < 0.0001:
			tangent = Vector3(1.0, 0.0, 0.0)
		else:
			tangent = tangent.normalized()

		var in_len: float = minf(d_prev * 0.34, 7.2) if (is_closed or i > 0) else 0.0
		var out_len: float = minf(d_next * 0.34, 7.2) if (is_closed or i < count - 1) else 0.0
		curve.add_point(p_curr, -tangent * in_len, tangent * out_len)

	if is_closed:
		var p0: Vector3 = pts[0]
		var p_last: Vector3 = pts[count - 1]
		var p1: Vector3 = pts[1]
		var t0: Vector3 = (p1 - p_last).normalized()
		var in_l: float = minf(p0.distance_to(p_last) * 0.34, 7.2)
		var out_l: float = minf(p0.distance_to(p1) * 0.34, 7.2)
		curve.add_point(p0, -t0 * in_l, t0 * out_l)

	return curve


static func compute_node_arc_lengths(curve: Curve3D, node_count: int, is_closed: bool) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	var total: int = node_count + (1 if is_closed else 0)
	result.resize(total)
	if curve.point_count == 0:
		return result
	for i in range(mini(total, curve.point_count)):
		var pt: Vector3 = curve.get_point_position(i)
		if i == 0:
			result[i] = 0.0
		elif is_closed and i == total - 1:
			result[i] = curve.get_baked_length()
		else:
			result[i] = curve.get_closest_offset(pt)
	# Ensure monotonically increasing
	for i in range(1, result.size()):
		if result[i] < result[i - 1]:
			result[i] = result[i - 1] + 0.1
	return result


static func sample_frame(
	curve: Curve3D,
	nodes: Array,
	node_offsets: PackedFloat32Array,
	is_closed: bool,
	dist: float
) -> Dictionary:
	var total_len: float = curve.get_baked_length()
	if total_len < 0.01 or nodes.size() < 2:
		return {
			"pos": Vector3.ZERO,
			"forward": Vector3.FORWARD,
			"right": Vector3.RIGHT,
			"up": Vector3.UP,
			"bank_deg": 0.0,
			"seg_type": SEG_STANDARD,
			"launch_g": 1.0,
		}

	var s: float = fposmod(dist, total_len) if is_closed else clampf(dist, 0.0, total_len)
	var pos: Vector3 = curve.sample_baked(s, true)
	var ds: float = 0.35
	var s_ahead: float = fposmod(s + ds, total_len) if is_closed else minf(s + ds, total_len)
	var s_behind: float = fposmod(s - ds, total_len) if is_closed else maxf(s - ds, 0.0)
	var fwd: Vector3 = curve.sample_baked(s_ahead, true) - curve.sample_baked(s_behind, true)
	if fwd.length_squared() < 0.00001:
		fwd = Vector3(1.0, 0.0, 0.0)
	else:
		fwd = fwd.normalized()

	# Find segment index & smoothly interpolate banking
	var seg_idx: int = 0
	var seg_t: float = 0.0
	var n_count: int = nodes.size()
	for i in range(node_offsets.size() - 1):
		if s >= node_offsets[i] and s <= node_offsets[i + 1]:
			seg_idx = i % n_count
			var span: float = maxf(node_offsets[i + 1] - node_offsets[i], 0.001)
			seg_t = clampf((s - node_offsets[i]) / span, 0.0, 1.0)
			break

	var next_idx: int = (seg_idx + 1) % n_count if is_closed else mini(seg_idx + 1, n_count - 1)
	var b0: float = float(nodes[seg_idx].get("bank_deg", 0.0))
	var b1: float = float(nodes[next_idx].get("bank_deg", 0.0))
	# Smoothstep hermite interpolation for silky banking transitions
	var st_val: float = seg_t * seg_t * (3.0 - 2.0 * seg_t)
	var bank_deg: float = lerpf(b0, b1, st_val)

	var has_up0: bool = nodes[seg_idx].has("up_vec")
	var has_up1: bool = nodes[next_idx].has("up_vec")
	var right: Vector3
	var up: Vector3

	if has_up0 or has_up1:
		# Continuous gimbal-lock-free up-vector interpolation for inversions (Loop, Corkscrew, Zero-G Roll)
		var u0: Vector3 = nodes[seg_idx]["up_vec"] if has_up0 else _banked_world_up(fwd, b0)
		var u1: Vector3 = nodes[next_idx]["up_vec"] if has_up1 else _banked_world_up(fwd, b1)
		var interp_up: Vector3 = u0.lerp(u1, st_val)
		if interp_up.length_squared() < 0.0001:
			interp_up = u0.cross(fwd)
		interp_up = interp_up.normalized()
		var up_proj: Vector3 = interp_up - fwd * interp_up.dot(fwd)
		if up_proj.length_squared() < 0.0001:
			var alt := Vector3.RIGHT if absf(fwd.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
			up_proj = fwd.cross(alt)
		up = up_proj.normalized()
		right = fwd.cross(up).normalized()
		up = right.cross(fwd).normalized()
	else:
		var bank_rad: float = deg_to_rad(bank_deg)
		# Build stable world-up frame then apply inward banking roll:
		# Positive bank_deg banks INTO a right turn (right rail drops, up leans toward +flat_right).
		var world_up := Vector3.UP
		if absf(fwd.dot(world_up)) > 0.96:
			world_up = Vector3.FORWARD
		var flat_right: Vector3 = fwd.cross(world_up).normalized()
		var flat_up: Vector3 = flat_right.cross(fwd).normalized()

		right = (flat_right * cos(bank_rad) - flat_up * sin(bank_rad)).normalized()
		up = right.cross(fwd).normalized()

	return {
		"pos": pos,
		"forward": fwd,
		"right": right,
		"up": up,
		"bank_deg": bank_deg,
		"seg_type": int(nodes[seg_idx].get("seg_type", SEG_STANDARD)),
		"launch_g": float(nodes[seg_idx].get("launch_g", 1.1)),
	}


static func _banked_world_up(fwd: Vector3, bank_deg: float) -> Vector3:
	var bank_rad: float = deg_to_rad(bank_deg)
	var world_up := Vector3.UP
	if absf(fwd.dot(world_up)) > 0.96:
		world_up = Vector3.FORWARD
	var flat_right: Vector3 = fwd.cross(world_up).normalized()
	var flat_up: Vector3 = flat_right.cross(fwd).normalized()
	var right: Vector3 = (flat_right * cos(bank_rad) - flat_up * sin(bank_rad)).normalized()
	return right.cross(fwd).normalized()


static func sample_tangent(curve: Curve3D, is_closed: bool, dist: float) -> Vector3:
	## Fast forward-tangent sampler for curvature dT/ds without full banking/frame lookup.
	var total_len: float = curve.get_baked_length()
	if total_len < 0.01:
		return Vector3.FORWARD
	var s: float = fposmod(dist, total_len) if is_closed else clampf(dist, 0.0, total_len)
	var ds: float = 0.35
	var s_ahead: float = fposmod(s + ds, total_len) if is_closed else minf(s + ds, total_len)
	var s_behind: float = fposmod(s - ds, total_len) if is_closed else maxf(s - ds, 0.0)
	var fwd: Vector3 = curve.sample_baked(s_ahead, true) - curve.sample_baked(s_behind, true)
	if fwd.length_squared() < 0.00001:
		return Vector3(1.0, 0.0, 0.0)
	return fwd.normalized()


static func rebuild_coaster_visuals(
	parent: Node3D,
	curve: Curve3D,
	nodes: Array,
	node_offsets: PackedFloat32Array,
	is_closed: bool,
	mats: ProceduralMaterials,
	terrain: TerrainOcean,
	use_crimson: bool,
	coaster_name: String = "VALKYRIE ARC"
) -> Dictionary:
	## Clears previous track children and builds:
	## - Rails & spine meshes
	## - Cross-ties, catwalk stairs, alpine-coastal station, warm+cyan track LEDs
	## - Matte-charcoal tubular steel supports, bolted base flanges, collar brackets,
	##   diagonal cliff cross-bracing & stepped weathered concrete footers
	for child in parent.get_children():
		child.queue_free()

	var total_len: float = curve.get_baked_length()
	if total_len < 1.0 or nodes.size() < 2:
		return {}

	var step: float = 1.45
	var samples: Array[Dictionary] = []
	var s: float = 0.0
	while s < total_len:
		samples.append(sample_frame(curve, nodes, node_offsets, is_closed, s))
		s += step
	if is_closed:
		samples.append(samples[0])
	else:
		samples.append(sample_frame(curve, nodes, node_offsets, is_closed, total_len))

	var st_rails := SurfaceTool.new()
	st_rails.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_spine := SurfaceTool.new()
	st_spine.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_ties := SurfaceTool.new()
	st_ties.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_catwalk := SurfaceTool.new()
	st_catwalk.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_led := SurfaceTool.new()
	st_led.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_warm_led := SurfaceTool.new()
	st_warm_led.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_supports := SurfaceTool.new()
	st_supports.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_flanges := SurfaceTool.new()
	st_flanges.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_footers := SurfaceTool.new()
	st_footers.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half_g: float = RAIL_GAUGE * 0.5

	for i in range(samples.size() - 1):
		var f0: Dictionary = samples[i]
		var f1: Dictionary = samples[i + 1]

		var p0: Vector3 = f0["pos"]
		var r0: Vector3 = f0["right"]
		var u0: Vector3 = f0["up"]
		var p1: Vector3 = f1["pos"]
		var r1: Vector3 = f1["right"]
		var u1: Vector3 = f1["up"]
		var seg_type: int = int(f0["seg_type"])

		# 1. Twin tubular running rails (6-sided extruded tubes)
		_extrude_tube_segment(st_rails, p0 - r0 * half_g, r0, u0, p1 - r1 * half_g, r1, u1, RAIL_RADIUS, 6)
		_extrude_tube_segment(st_rails, p0 + r0 * half_g, r0, u0, p1 + r1 * half_g, r1, u1, RAIL_RADIUS, 6)

		# 2. Heavy central box-beam spine
		_extrude_box_segment(
			st_spine,
			p0 + u0 * SPINE_OFFSET_Y, r0, u0,
			p1 + u1 * SPINE_OFFSET_Y, r1, u1,
			SPINE_HALF_W, SPINE_HALF_H
		)

		# 3. Sleek dual track LED trim along spine flanks (warm lower trim + cyan upper edge)
		_extrude_quad(
			st_warm_led,
			p0 + u0 * (SPINE_OFFSET_Y + 0.04) + r0 * (SPINE_HALF_W + 0.018),
			p0 + u0 * (SPINE_OFFSET_Y - 0.05) + r0 * (SPINE_HALF_W + 0.018),
			p1 + u1 * (SPINE_OFFSET_Y - 0.05) + r1 * (SPINE_HALF_W + 0.018),
			p1 + u1 * (SPINE_OFFSET_Y + 0.04) + r1 * (SPINE_HALF_W + 0.018)
		)
		_extrude_quad(
			st_warm_led,
			p0 + u0 * (SPINE_OFFSET_Y - 0.05) - r0 * (SPINE_HALF_W + 0.018),
			p0 + u0 * (SPINE_OFFSET_Y + 0.04) - r0 * (SPINE_HALF_W + 0.018),
			p1 + u1 * (SPINE_OFFSET_Y + 0.04) - r1 * (SPINE_HALF_W + 0.018),
			p1 + u1 * (SPINE_OFFSET_Y - 0.05) - r1 * (SPINE_HALF_W + 0.018)
		)
		# Crisp cyan accent underside channel on launch / lift / brake or alternating crest glow
		if seg_type == SEG_CHAIN_LIFT or seg_type == SEG_LSM_LAUNCH or (i % 4 == 0):
			_extrude_quad(
				st_led,
				p0 + u0 * (SPINE_OFFSET_Y - SPINE_HALF_H - 0.015) - r0 * 0.08,
				p0 + u0 * (SPINE_OFFSET_Y - SPINE_HALF_H - 0.015) + r0 * 0.08,
				p1 + u1 * (SPINE_OFFSET_Y - SPINE_HALF_H - 0.015) + r1 * 0.08,
				p1 + u1 * (SPINE_OFFSET_Y - SPINE_HALF_H - 0.015) - r1 * 0.08
			)

		# 4. Cross-ties every sample (1.25m fixed interval)
		_add_crosstie(st_ties, p0, r0, u0, f0["forward"], half_g)

		# 5. Chain-lift steel catwalk stairs & safety handrails + LSM fins
		if seg_type == SEG_CHAIN_LIFT:
			var cw_side: float = 1.0
			var cw_in0: Vector3 = p0 + r0 * (half_g + 0.25) * cw_side - u0 * 0.25
			var cw_out0: Vector3 = p0 + r0 * (half_g + 1.15) * cw_side - u0 * 0.25
			var cw_in1: Vector3 = p1 + r1 * (half_g + 0.25) * cw_side - u1 * 0.25
			var cw_out1: Vector3 = p1 + r1 * (half_g + 1.15) * cw_side - u1 * 0.25
			_extrude_quad(st_catwalk, cw_in0, cw_out0, cw_out1, cw_in1)
			# Safety handrail
			var hr0: Vector3 = cw_out0 + u0 * 1.05
			var hr1: Vector3 = cw_out1 + u1 * 1.05
			_extrude_box_segment(st_catwalk, hr0, r0, u0, hr1, r1, u1, 0.04, 0.04)
			if i % 2 == 0:
				_add_box_prism(st_catwalk, cw_out0 + u0 * 0.52, r0, u0, f0["forward"], Vector3(0.05, 1.05, 0.05))
		elif seg_type == SEG_LSM_LAUNCH or seg_type == SEG_BRAKE_RUN:
			# Magnetic stator / eddy-current brake fins between rails
			_add_box_prism(st_catwalk, p0 - u0 * 0.14, r0, u0, f0["forward"], Vector3(0.18, 0.16, 0.85))

		# 6. Engineered metallic steel tubular support columns, bolted base flanges,
		#    steel collar brackets & diagonal cliff cross-bracing every ~11m (upright sections only)
		if i > 1 and i % 9 == 0 and seg_type != SEG_STATION and u0.y > 0.25:
			var g_y: float = terrain.get_terrain_height(p0.x, p0.z) if terrain != null else 0.0
			var spine_center: Vector3 = p0 + u0 * SPINE_OFFSET_Y
			var spine_bottom: Vector3 = p0 + u0 * (SPINE_OFFSET_Y - SPINE_HALF_H)
			var col_h: float = spine_bottom.y - g_y
			if col_h > 1.8 and col_h < 72.0:
				var foot_pos := Vector3(spine_bottom.x, g_y, spine_bottom.z)
				var col_top: Vector3 = spine_bottom - Vector3(0.0, 0.18, 0.0)
				var col_bot: Vector3 = foot_pos + Vector3(0.0, 0.65, 0.0)

				# Main galvanized/matte-charcoal tubular steel column (10-sided)
				_add_vertical_column(st_supports, col_bot, col_top, 0.36, 10)

				# Steel collar bracket + twin gusset fins wrapping the red box-beam spine
				_add_spine_collar_bracket(st_flanges, spine_center, spine_bottom, r0, u0, f0["forward"])

				# Bolted steel base flange + stepped textured concrete footer
				_add_bolted_base_flange(st_flanges, col_bot, 0.62)
				_add_concrete_footer(st_footers, foot_pos, 1.72)

				# Diagonal cross-bracing & battered A-frame leg on tall cliff supports (> 12.5m)
				if col_h > 12.5:
					var lat_dir := Vector3(r0.x, 0.0, r0.z)
					if lat_dir.length_squared() < 0.01:
						lat_dir = Vector3.RIGHT
					else:
						lat_dir = lat_dir.normalized()
					var spread: float = clampf(col_h * 0.22, 3.2, 7.2)
					var bx: float = spine_bottom.x + lat_dir.x * spread
					var bz: float = spine_bottom.z + lat_dir.z * spread
					var by: float = terrain.get_terrain_height(bx, bz) if terrain != null else g_y
					var brace_foot := Vector3(bx, by, bz)
					var brace_bot: Vector3 = brace_foot + Vector3(0.0, 0.55, 0.0)
					var brace_top: Vector3 = col_top - Vector3(0.0, 1.6, 0.0)

					# Secondary battered tubular leg
					_add_vertical_column(st_supports, brace_bot, brace_top, 0.26, 8)
					_add_bolted_base_flange(st_flanges, brace_bot, 0.48)
					_add_concrete_footer(st_footers, brace_foot, 1.32)

					# Horizontal tie-beam & diagonal X-bracing struts between main column and battered leg
					var mid_a: Vector3 = col_bot.lerp(col_top, 0.45)
					var mid_b: Vector3 = brace_bot.lerp(brace_top, 0.45)
					var hi_a: Vector3 = col_bot.lerp(col_top, 0.78)
					var hi_b: Vector3 = brace_bot.lerp(brace_top, 0.78)
					_add_vertical_column(st_supports, mid_a, mid_b, 0.14, 6)
					_add_vertical_column(st_supports, hi_a, hi_b, 0.13, 6)
					_add_vertical_column(st_supports, mid_a, hi_b, 0.11, 6)
					_add_vertical_column(st_supports, mid_b, hi_a, 0.11, 6)

	var track_meshes := {}
	track_meshes["rails"] = _commit_mesh(parent, "RunningRails", st_rails, mats.rail_steel, true)
	track_meshes["spine"] = _commit_mesh(parent, "TrackSpine", st_spine, mats.spine_crimson if use_crimson else mats.spine_titanium, true)
	track_meshes["ties"] = _commit_mesh(parent, "CrossTies", st_ties, mats.spine_titanium, true)
	track_meshes["catwalk"] = _commit_mesh(parent, "Catwalks", st_catwalk, mats.catwalk_metal, true)
	track_meshes["leds"] = _commit_mesh(parent, "TrackLEDs", st_led, mats.track_led_mat, false)
	track_meshes["warm_leds"] = _commit_mesh(parent, "TrackWarmLEDs", st_warm_led, mats.warm_led_trim, false)
	track_meshes["supports"] = _commit_mesh(parent, "SteelSupports", st_supports, mats.support_steel, true)
	track_meshes["flanges"] = _commit_mesh(parent, "SupportFlangesAndCollars", st_flanges, mats.steel_flange, true)
	track_meshes["footers"] = _commit_mesh(parent, "ConcreteFooters", st_footers, mats.concrete_footer, true)

	# Build sleek alpine-coastal steel-and-glass Station building on the first station segment
	_build_station_structure(parent, samples, mats, terrain, coaster_name)

	return track_meshes


static func build_heatmap_mesh(
	parent: Node3D,
	curve: Curve3D,
	nodes: Array,
	node_offsets: PackedFloat32Array,
	is_closed: bool,
	telemetry_samples: Array,
	mode: int,
	mats: ProceduralMaterials
) -> MeshInstance3D:
	var existing: Node = parent.get_node_or_null("TelemetryHeatmap")
	if existing != null:
		existing.queue_free()

	if mode == HEATMAP_NONE or telemetry_samples.size() < 2:
		return null

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half_w: float = RAIL_GAUGE * 0.62
	for i in range(telemetry_samples.size() - 1):
		var a: Dictionary = telemetry_samples[i]
		var b: Dictionary = telemetry_samples[i + 1]
		var fa: Dictionary = sample_frame(curve, nodes, node_offsets, is_closed, float(a["s"]))
		var fb: Dictionary = sample_frame(curve, nodes, node_offsets, is_closed, float(b["s"]))

		var ca: Color = _telemetry_color(a, mode)
		var cb: Color = _telemetry_color(b, mode)

		var pa: Vector3 = fa["pos"] + fa["up"] * 0.14
		var pb: Vector3 = fb["pos"] + fb["up"] * 0.14
		var ra: Vector3 = fa["right"] * half_w
		var rb: Vector3 = fb["right"] * half_w

		st.set_color(ca)
		st.add_vertex(pa - ra)
		st.set_color(ca)
		st.add_vertex(pa + ra)
		st.set_color(cb)
		st.add_vertex(pb + rb)

		st.set_color(ca)
		st.add_vertex(pa - ra)
		st.set_color(cb)
		st.add_vertex(pb + rb)
		st.set_color(cb)
		st.add_vertex(pb - rb)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var inst := MeshInstance3D.new()
	inst.name = "TelemetryHeatmap"
	inst.mesh = mesh
	inst.material_override = mats.heatmap_mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


static func _telemetry_color(sample: Dictionary, mode: int) -> Color:
	if mode == HEATMAP_SPEED:
		var kmh: float = float(sample["speed_ms"]) * 3.6
		var t: float = clampf(kmh / 120.0, 0.0, 1.0)
		if t < 0.35:
			return Color(0.12, 0.45, 0.95).lerp(Color(0.08, 0.90, 0.85), t / 0.35)
		elif t < 0.72:
			return Color(0.08, 0.90, 0.85).lerp(Color(0.98, 0.78, 0.12), (t - 0.35) / 0.37)
		else:
			return Color(0.98, 0.78, 0.12).lerp(Color(1.0, 0.18, 0.16), (t - 0.72) / 0.28)
	elif mode == HEATMAP_VERTICAL_G:
		var vg: float = float(sample["vert_g"])
		if vg > 5.0 or vg < -1.8:
			return Color(1.0, 0.08, 0.12)
		elif vg < 0.3:
			return Color(0.22, 0.85, 1.0)
		elif vg < 2.8:
			return Color(0.18, 0.86, 0.42).lerp(Color(0.95, 0.82, 0.18), clampf((vg - 1.0) / 1.8, 0.0, 1.0))
		else:
			return Color(0.95, 0.82, 0.18).lerp(Color(1.0, 0.32, 0.12), clampf((vg - 2.8) / 2.2, 0.0, 1.0))
	elif mode == HEATMAP_LATERAL_G:
		var lg: float = absf(float(sample["lat_g"]))
		if lg > 2.2:
			return Color(1.0, 0.06, 0.14)
		elif lg < 0.8:
			return Color(0.15, 0.85, 0.45).lerp(Color(0.92, 0.85, 0.18), lg / 0.8)
		else:
			return Color(0.92, 0.85, 0.18).lerp(Color(1.0, 0.25, 0.12), clampf((lg - 0.8) / 1.4, 0.0, 1.0))
	elif mode == HEATMAP_AIRTIME:
		var vg: float = float(sample["vert_g"])
		if vg < 0.2:
			var t: float = clampf((0.2 - vg) / 1.2, 0.0, 1.0)
			return Color(0.15, 0.82, 1.0).lerp(Color(1.0, 0.92, 0.25), t)
		return Color(0.18, 0.22, 0.28)
	return Color.WHITE


static func _build_station_structure(
	parent: Node3D,
	samples: Array[Dictionary],
	mats: ProceduralMaterials,
	terrain: TerrainOcean,
	coaster_name: String
) -> void:
	var station_samples: Array[Dictionary] = []
	for smp in samples:
		if int(smp["seg_type"]) == SEG_STATION:
			station_samples.append(smp)
	if station_samples.is_empty():
		return

	var mid: Dictionary = station_samples[station_samples.size() / 2]
	var pos: Vector3 = mid["pos"]
	var fwd: Vector3 = mid["forward"]
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	if flat_fwd.length_squared() < 0.001:
		flat_fwd = Vector3.RIGHT
	else:
		flat_fwd = flat_fwd.normalized()

	var station_node := Node3D.new()
	station_node.name = "CoasterStation"
	var basis := Basis.looking_at(flat_fwd, Vector3.UP)
	station_node.transform = Transform3D(basis, pos)
	parent.add_child(station_node)

	var station_len: float = clampf(float(station_samples.size()) * 1.25, 13.0, 19.0)
	var g_y: float = terrain.get_terrain_height(pos.x, pos.z) if terrain != null else pos.y - 2.8
	var h_down: float = maxf(pos.y - g_y, 1.2)

	# 1. Textured concrete foundation plinth anchored cleanly into terrain
	for side in [-1.0, 1.0]:
		var plinth := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(2.8, h_down + 0.6, station_len + 0.8)
		plinth.mesh = pbox
		plinth.material_override = mats.concrete_footer
		plinth.position = Vector3(side * 2.35, -0.5 - h_down * 0.5, 0.0)
		station_node.add_child(plinth)

		# Warm cedar boarding platform deck + dark steel edge nosing
		var deck := MeshInstance3D.new()
		var dbox := BoxMesh.new()
		dbox.size = Vector3(2.65, 0.24, station_len)
		deck.mesh = dbox
		deck.material_override = mats.arch_timber
		deck.position = Vector3(side * 2.25, -0.22, 0.0)
		station_node.add_child(deck)

		var nosing := MeshInstance3D.new()
		var nbox := BoxMesh.new()
		nbox.size = Vector3(0.14, 0.26, station_len)
		nosing.mesh = nbox
		nosing.material_override = mats.arch_dark_steel
		nosing.position = Vector3(side * 0.96, -0.22, 0.0)
		station_node.add_child(nosing)

		# Glass windbreak curtain walls along outer sides (with dark steel mullions)
		var glass_wall := MeshInstance3D.new()
		var gwbox := BoxMesh.new()
		gwbox.size = Vector3(0.10, 2.5, station_len - 2.2)
		glass_wall.mesh = gwbox
		glass_wall.material_override = mats.arch_glass
		glass_wall.position = Vector3(side * 3.45, 1.15, 0.0)
		station_node.add_child(glass_wall)

		# Metal queue stanchions & boarding safety rails along inner platform edge
		var rail_top := MeshInstance3D.new()
		var rmesh := CylinderMesh.new()
		rmesh.top_radius = 0.035
		rmesh.bottom_radius = 0.035
		rmesh.height = station_len - 1.6
		rmesh.radial_segments = 6
		rail_top.mesh = rmesh
		rail_top.material_override = mats.rail_steel
		rail_top.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		rail_top.position = Vector3(side * 1.18, 0.92, 0.0)
		station_node.add_child(rail_top)

		var rail_mid := MeshInstance3D.new()
		rail_mid.mesh = rmesh
		rail_mid.material_override = mats.rail_steel
		rail_mid.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		rail_mid.position = Vector3(side * 1.18, 0.50, 0.0)
		station_node.add_child(rail_mid)

		var post_count: int = 7
		for pi in range(post_count):
			var pz: float = lerpf(-station_len * 0.44, station_len * 0.44, float(pi) / float(post_count - 1))
			var post := MeshInstance3D.new()
			var post_m := CylinderMesh.new()
			post_m.top_radius = 0.04
			post_m.bottom_radius = 0.055
			post_m.height = 1.05
			post_m.radial_segments = 6
			post.mesh = post_m
			post.material_override = mats.arch_dark_steel
			post.position = Vector3(side * 1.18, 0.42, pz)
			station_node.add_child(post)

	# 2. Dark anthracite steel architectural portal frames (4 bays)
	var frame_count: int = 4
	for fi in range(frame_count):
		var fz: float = lerpf(-station_len * 0.44, station_len * 0.44, float(fi) / float(frame_count - 1))
		for side in [-1.0, 1.0]:
			var col := MeshInstance3D.new()
			var cbox := BoxMesh.new()
			cbox.size = Vector3(0.32, 4.75, 0.36)
			col.mesh = cbox
			col.material_override = mats.arch_dark_steel
			col.position = Vector3(side * 3.50, 2.15, fz)
			station_node.add_child(col)

			# Bolted column foot plate
			var foot_p := MeshInstance3D.new()
			var fbox := BoxMesh.new()
			fbox.size = Vector3(0.56, 0.14, 0.56)
			foot_p.mesh = fbox
			foot_p.material_override = mats.steel_flange
			foot_p.position = Vector3(side * 3.50, -0.05, fz)
			station_node.add_child(foot_p)

		# Overhead steel portal cross-beam
		var beam := MeshInstance3D.new()
		var bbox := BoxMesh.new()
		bbox.size = Vector3(7.4, 0.28, 0.30)
		beam.mesh = bbox
		beam.material_override = mats.arch_dark_steel
		beam.position = Vector3(0.0, 4.42, fz)
		station_node.add_child(beam)

	# 3. Cantilevered dark steel roof fascia + warm slatted cedar timber soffit + glass skylight
	var roof_top := MeshInstance3D.new()
	var rtbox := BoxMesh.new()
	rtbox.size = Vector3(8.4, 0.26, station_len + 2.0)
	roof_top.mesh = rtbox
	roof_top.material_override = mats.arch_dark_steel
	roof_top.position = Vector3(0.0, 4.68, 0.0)
	station_node.add_child(roof_top)

	var soffit := MeshInstance3D.new()
	var sfbox := BoxMesh.new()
	sfbox.size = Vector3(7.9, 0.14, station_len + 1.4)
	soffit.mesh = sfbox
	soffit.material_override = mats.arch_slatted_timber
	soffit.position = Vector3(0.0, 4.50, 0.0)
	station_node.add_child(soffit)

	var skylight := MeshInstance3D.new()
	var skbox := BoxMesh.new()
	skbox.size = Vector3(3.4, 0.14, station_len - 1.0)
	skylight.mesh = skbox
	skylight.material_override = mats.arch_glass
	skylight.position = Vector3(0.0, 4.84, 0.0)
	station_node.add_child(skylight)

	# 4. Warm glowing LED trim wrapping the entire station eaves (pops at Twilight & Night!)
	for side in [-1.0, 1.0]:
		var eave_led := MeshInstance3D.new()
		var elbox := BoxMesh.new()
		elbox.size = Vector3(0.10, 0.09, station_len + 1.9)
		eave_led.mesh = elbox
		eave_led.material_override = mats.warm_led_trim
		eave_led.position = Vector3(side * 4.18, 4.54, 0.0)
		station_node.add_child(eave_led)

		# Interior warm linear soffit lights
		var soffit_led := MeshInstance3D.new()
		var slbox := BoxMesh.new()
		slbox.size = Vector3(0.18, 0.08, station_len - 1.4)
		soffit_led.mesh = slbox
		soffit_led.material_override = mats.station_light_mat
		soffit_led.position = Vector3(side * 2.15, 4.40, 0.0)
		station_node.add_child(soffit_led)

	for end_z in [-1.0, 1.0]:
		var end_led := MeshInstance3D.new()
		var ezbox := BoxMesh.new()
		ezbox.size = Vector3(8.35, 0.09, 0.10)
		end_led.mesh = ezbox
		end_led.material_override = mats.warm_led_trim
		end_led.position = Vector3(0.0, 4.54, end_z * (station_len * 0.5 + 0.98))
		station_node.add_child(end_led)

	# 5. Glowing minimalist architectural station signage on the promenade-facing side
	var sign_plate := MeshInstance3D.new()
	var spbox := BoxMesh.new()
	spbox.size = Vector3(0.16, 0.85, 6.4)
	sign_plate.mesh = spbox
	sign_plate.material_override = mats.arch_dark_steel
	sign_plate.position = Vector3(-4.26, 4.72, 0.0)
	station_node.add_child(sign_plate)

	var sign_lbl := Label3D.new()
	sign_lbl.text = coaster_name.to_upper()
	sign_lbl.font_size = 44
	sign_lbl.outline_size = 8
	sign_lbl.modulate = Color(1.0, 0.92, 0.74)
	sign_lbl.position = Vector3(-4.38, 4.72, 0.0)
	sign_lbl.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	station_node.add_child(sign_lbl)


static func _add_spine_collar_bracket(st: SurfaceTool, spine_center: Vector3, spine_bottom: Vector3, r: Vector3, u: Vector3, f: Vector3) -> void:
	# Heavy wrap-around steel collar saddle + twin gusset fins joining column to crimson box-beam spine
	_add_box_prism(st, spine_center, r, u, f, Vector3(SPINE_HALF_W * 2.28, SPINE_HALF_H * 2.28, 0.56))
	_add_box_prism(st, spine_bottom - Vector3(0.0, 0.22, 0.0), Vector3.RIGHT, Vector3.UP, Vector3.FORWARD, Vector3(0.92, 0.24, 0.92))


static func _add_bolted_base_flange(st: SurfaceTool, flange_pos: Vector3, half_w: float) -> void:
	# Heavy bolted steel baseplate + 4 anchor bolt caps + vertical stiffener gussets
	_add_box_prism(st, flange_pos, Vector3.RIGHT, Vector3.UP, Vector3.FORWARD, Vector3(half_w * 2.0, 0.14, half_w * 2.0))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var bp := flange_pos + Vector3(sx * half_w * 0.74, 0.12, sz * half_w * 0.74)
			_add_box_prism(st, bp, Vector3.RIGHT, Vector3.UP, Vector3.FORWARD, Vector3(0.11, 0.14, 0.11))
	# Gusset ribs
	_add_box_prism(st, flange_pos + Vector3(0.0, 0.26, 0.0), Vector3.RIGHT, Vector3.UP, Vector3.FORWARD, Vector3(half_w * 1.55, 0.38, 0.10))
	_add_box_prism(st, flange_pos + Vector3(0.0, 0.26, 0.0), Vector3.RIGHT, Vector3.UP, Vector3.FORWARD, Vector3(0.10, 0.38, half_w * 1.55))


static func _commit_mesh(parent: Node3D, node_name: String, st: SurfaceTool, mat: Material, cast_shadows: bool) -> MeshInstance3D:
	st.generate_normals()
	var m: ArrayMesh = st.commit()
	if m.get_surface_count() == 0:
		return null
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = m
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


static func _extrude_tube_segment(
	st: SurfaceTool,
	p0: Vector3, r0: Vector3, u0: Vector3,
	p1: Vector3, r1: Vector3, u1: Vector3,
	radius: float,
	sides: int
) -> void:
	for s in range(sides):
		var a0: float = float(s) / float(sides) * TAU
		var a1: float = float(s + 1) / float(sides) * TAU
		var c0: float = cos(a0) * radius
		var sn0: float = sin(a0) * radius
		var c1: float = cos(a1) * radius
		var sn1: float = sin(a1) * radius

		var v00: Vector3 = p0 + r0 * c0 + u0 * sn0
		var v01: Vector3 = p0 + r0 * c1 + u0 * sn1
		var v10: Vector3 = p1 + r1 * c0 + u1 * sn0
		var v11: Vector3 = p1 + r1 * c1 + u1 * sn1

		_extrude_quad(st, v00, v01, v11, v10)


static func _extrude_box_segment(
	st: SurfaceTool,
	p0: Vector3, r0: Vector3, u0: Vector3,
	p1: Vector3, r1: Vector3, u1: Vector3,
	hw: float, hh: float
) -> void:
	var corners := [
		Vector2(-hw, -hh),
		Vector2(hw, -hh),
		Vector2(hw, hh),
		Vector2(-hw, hh),
	]
	for i in range(4):
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var v00: Vector3 = p0 + r0 * a.x + u0 * a.y
		var v01: Vector3 = p0 + r0 * b.x + u0 * b.y
		var v10: Vector3 = p1 + r1 * a.x + u1 * a.y
		var v11: Vector3 = p1 + r1 * b.x + u1 * b.y
		_extrude_quad(st, v00, v01, v11, v10)


static func _add_crosstie(st: SurfaceTool, p: Vector3, r: Vector3, u: Vector3, f: Vector3, half_g: float) -> void:
	var tie_center: Vector3 = p + u * (SPINE_OFFSET_Y * 0.55)
	_add_box_prism(st, tie_center, r, u, f, Vector3(half_g * 2.08, 0.14, 0.18))
	_add_box_prism(st, p - r * half_g + u * (SPINE_OFFSET_Y * 0.25), r, u, f, Vector3(0.14, absf(SPINE_OFFSET_Y * 0.55), 0.16))
	_add_box_prism(st, p + r * half_g + u * (SPINE_OFFSET_Y * 0.25), r, u, f, Vector3(0.14, absf(SPINE_OFFSET_Y * 0.55), 0.16))


static func _add_box_prism(st: SurfaceTool, center: Vector3, r: Vector3, u: Vector3, f: Vector3, size: Vector3) -> void:
	var hx: Vector3 = r * (size.x * 0.5)
	var hy: Vector3 = u * (size.y * 0.5)
	var hz: Vector3 = f * (size.z * 0.5)

	var p000: Vector3 = center - hx - hy - hz
	var p100: Vector3 = center + hx - hy - hz
	var p110: Vector3 = center + hx + hy - hz
	var p010: Vector3 = center - hx + hy - hz
	var p001: Vector3 = center - hx - hy + hz
	var p101: Vector3 = center + hx - hy + hz
	var p111: Vector3 = center + hx + hy + hz
	var p011: Vector3 = center - hx + hy + hz

	_extrude_quad(st, p010, p110, p111, p011)
	_extrude_quad(st, p001, p101, p100, p000)
	_extrude_quad(st, p100, p101, p111, p110)
	_extrude_quad(st, p001, p000, p010, p011)
	_extrude_quad(st, p000, p100, p110, p010)
	_extrude_quad(st, p101, p001, p011, p111)


static func _add_vertical_column(st: SurfaceTool, p_bot: Vector3, p_top: Vector3, radius: float, sides: int) -> void:
	var axis: Vector3 = (p_top - p_bot).normalized()
	var ref_v := Vector3.RIGHT if absf(axis.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var r: Vector3 = axis.cross(ref_v).normalized()
	var u: Vector3 = r.cross(axis).normalized()
	_extrude_tube_segment(st, p_bot, r, u, p_top, r, u, radius, sides)


static func _add_concrete_footer(st: SurfaceTool, foot_pos: Vector3, width: float) -> void:
	# Stepped weathered concrete pedestal anchored deep into terrain slopes
	_add_box_prism(st, foot_pos + Vector3(0.0, -0.55, 0.0), Vector3.RIGHT, Vector3.UP, Vector3.FORWARD, Vector3(width * 1.18, 1.8, width * 1.18))
	_add_box_prism(st, foot_pos + Vector3(0.0, 0.42, 0.0), Vector3.RIGHT, Vector3.UP, Vector3.FORWARD, Vector3(width * 0.86, 0.46, width * 0.86))


static func _extrude_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)
