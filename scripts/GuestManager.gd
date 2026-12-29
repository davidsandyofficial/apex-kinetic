class_name GuestManager
extends Node3D

## Autonomous Guest Simulation with articulated resort guests walking along paths,
## dynamically filling visible stanchion queue lines at ride entrances, swarming rides
## during "Thrill Seekers Rush" crowd surge events, visiting pavilions, tracking the
## Guest Biometric Model (Adrenaline, Flow, Comfort, Motion Strain), and emitting live thoughts.

signal revenue_generated(amount: float, source: String)
signal park_thought_posted(thought: String)
signal crowd_surge_changed(active: bool, headline: String)

const MAX_GUESTS: int = 120

var guests: Array[Dictionary] = []
var avg_adrenaline: float = 68.0
var avg_flow: float = 78.0
var avg_comfort: float = 84.0
var avg_strain: float = 16.0
var surge_active: bool = false
var surge_remaining: float = 0.0

var _terrain: TerrainOcean
var _park_builder: ParkBuilder
var _coaster_system: CoasterSystem
var _spawn_timer: float = 0.0
var _thought_timer: float = 3.5
var _next_surge_timer: float = 18.0
var _queue_slot_cursors: Dictionary = {} # ride_key -> int
var _rng := RandomNumberGenerator.new()

var _shirt_mats: Array[StandardMaterial3D] = []
var _pants_mat: StandardMaterial3D
var _skin_mats: Array[StandardMaterial3D] = []
var _guest_torso_mesh: BoxMesh
var _guest_head_mesh: SphereMesh
var _guest_leg_mesh: BoxMesh


func setup(terrain: TerrainOcean, park_builder: ParkBuilder, coaster_system: CoasterSystem) -> void:
	_terrain = terrain
	_park_builder = park_builder
	_coaster_system = coaster_system
	_rng.seed = 40921

	_guest_torso_mesh = BoxMesh.new()
	_guest_torso_mesh.size = Vector3(0.42, 0.62, 0.24)
	_guest_head_mesh = SphereMesh.new()
	_guest_head_mesh.radius = 0.17
	_guest_head_mesh.height = 0.34
	_guest_head_mesh.radial_segments = 6
	_guest_head_mesh.rings = 4
	_guest_leg_mesh = BoxMesh.new()
	_guest_leg_mesh.size = Vector3(0.16, 0.72, 0.18)

	var shirt_palette: Array[Color] = [
		Color(0.18, 0.56, 0.86),
		Color(0.86, 0.30, 0.25),
		Color(0.22, 0.72, 0.52),
		Color(0.92, 0.72, 0.22),
		Color(0.68, 0.34, 0.78),
		Color(0.90, 0.90, 0.92),
		Color(0.18, 0.22, 0.28),
	]
	for col in shirt_palette:
		var sm := StandardMaterial3D.new()
		sm.albedo_color = col
		sm.roughness = 0.65
		_shirt_mats.append(sm)

	_pants_mat = StandardMaterial3D.new()
	_pants_mat.albedo_color = Color(0.16, 0.19, 0.24)
	_pants_mat.roughness = 0.8

	for sc in [Color(0.88, 0.72, 0.60), Color(0.76, 0.56, 0.42), Color(0.54, 0.36, 0.24)]:
		var sk := StandardMaterial3D.new()
		sk.albedo_color = sc
		sk.roughness = 0.62
		_skin_mats.append(sk)

	# Populate 44 active guests immediately on launch, with initial riders already queueing at rides!
	for i in range(44):
		_spawn_guest(true)
		if i < 10:
			_assign_next_goal(guests[guests.size() - 1], 0.0, true)


func reset_guest_targets() -> void:
	## Reassigns all guest targets cleanly after loading a saved park.
	_queue_slot_cursors.clear()
	for g in guests:
		g["wait_timer"] = 0.0
		g["intent"] = "walk"
		g["intent_id"] = -1
		g["target"] = _pick_next_target()


func _spawn_guest(spread_on_paths: bool) -> void:
	if guests.size() >= MAX_GUESTS:
		return

	var root := Node3D.new()
	root.name = "Guest_%d" % guests.size()
	add_child(root)

	var shirt_m: StandardMaterial3D = _shirt_mats[_rng.randi() % _shirt_mats.size()]
	var skin_m: StandardMaterial3D = _skin_mats[_rng.randi() % _skin_mats.size()]

	# Articulated lightweight guest rig (torso, head, left leg, right leg)
	var torso := MeshInstance3D.new()
	torso.mesh = _guest_torso_mesh
	torso.material_override = shirt_m
	torso.position = Vector3(0.0, 1.05, 0.0)
	root.add_child(torso)

	var head := MeshInstance3D.new()
	head.mesh = _guest_head_mesh
	head.material_override = skin_m
	head.position = Vector3(0.0, 1.54, 0.0)
	root.add_child(head)

	var leg_l := MeshInstance3D.new()
	leg_l.mesh = _guest_leg_mesh
	leg_l.material_override = _pants_mat
	leg_l.position = Vector3(-0.11, 0.38, 0.0)
	root.add_child(leg_l)

	var leg_r := MeshInstance3D.new()
	leg_r.mesh = _guest_leg_mesh
	leg_r.material_override = _pants_mat
	leg_r.position = Vector3(0.11, 0.38, 0.0)
	root.add_child(leg_r)

	var start_pos := Vector3(-32.0, _terrain.get_terrain_height(-32.0, 0.0), _rng.randf_range(-2.5, 2.5))
	if spread_on_paths and not _park_builder.path_points.is_empty():
		var pp: Vector3 = _park_builder.path_points[_rng.randi() % _park_builder.path_points.size()]
		start_pos = pp + Vector3(_rng.randf_range(-1.4, 1.4), 0.1, _rng.randf_range(-1.4, 1.4))
	root.position = start_pos

	var g: Dictionary = {
		"root": root,
		"leg_l": leg_l,
		"leg_r": leg_r,
		"pos": start_pos,
		"target": _pick_next_target(),
		"speed": _rng.randf_range(2.2, 3.3),
		"stride_phase": _rng.randf_range(0.0, TAU),
		"wait_timer": 0.0,
		"cash": _rng.randf_range(75.0, 180.0),
		"energy": _rng.randf_range(65.0, 98.0),
		"hunger": _rng.randf_range(10.0, 45.0),
		"thrill_pref": _rng.randf_range(45.0, 95.0),
		"adrenaline": _rng.randf_range(55.0, 78.0),
		"flow": _rng.randf_range(72.0, 86.0),
		"comfort": _rng.randf_range(76.0, 92.0),
		"strain": _rng.randf_range(10.0, 22.0),
		"intent": "walk",
		"intent_id": -1,
		"in_queue": false,
	}
	guests.append(g)


func _pick_next_target() -> Vector3:
	if not _park_builder.path_points.is_empty():
		var pp: Vector3 = _park_builder.path_points[_rng.randi() % _park_builder.path_points.size()]
		return pp + Vector3(_rng.randf_range(-1.4, 1.4), 0.1, _rng.randf_range(-1.4, 1.4))
	return Vector3(_rng.randf_range(-22.0, 12.0), 12.1, _rng.randf_range(-10.0, 12.0))


func _pick_queue_slot(ride_key: String, slots: Array, fallback_pos: Vector3) -> Vector3:
	if slots.is_empty():
		return fallback_pos
	var cur: int = int(_queue_slot_cursors.get(ride_key, 0))
	var idx: int = cur % slots.size()
	_queue_slot_cursors[ride_key] = cur + 1
	var sp: Vector3 = slots[idx]
	return sp + Vector3(_rng.randf_range(-0.18, 0.18), 0.0, _rng.randf_range(-0.18, 0.18))


func _trigger_thrill_seekers_rush(night_factor: float) -> void:
	surge_active = true
	surge_remaining = 24.0
	var headline: String = "THRILL SEEKERS RUSH! Crowds are swarming Valkyrie Arc & Thrill Rides!"
	crowd_surge_changed.emit(true, headline)
	park_thought_posted.emit("THRILL SEEKERS RUSH: Peak-hour wave of adrenaline fans flooding the ride queues!")

	# Immediately redirect strolling guests toward open coaster & flat ride stanchion queues
	var redirected: int = 0
	for g in guests:
		if str(g["intent"]) == "walk" and redirected < 22:
			g["wait_timer"] = 0.0
			_assign_next_goal(g, night_factor, true)
			redirected += 1


func tick_guests(dt: float, sim_speed: float, park_rating: float, night_factor: float) -> void:
	var eff_dt: float = dt * sim_speed
	if eff_dt <= 0.0:
		return

	# Manage periodic "Thrill Seekers Rush" crowd surge events
	if surge_active:
		surge_remaining -= eff_dt
		if surge_remaining <= 0.0:
			surge_active = false
			_next_surge_timer = _rng.randf_range(52.0, 68.0)
			crowd_surge_changed.emit(false, "")
	else:
		_next_surge_timer -= eff_dt
		if _next_surge_timer <= 0.0:
			_trigger_thrill_seekers_rush(night_factor)

	# Grow guest count based on Park Rating, attractions, and active Rush surge
	var surge_bonus: int = 24 if surge_active else 0
	var desired_guests: int = clampi(
		int(30 + park_rating * 18.0 + _coaster_system.coasters.size() * 14 + _park_builder.attractions.size() * 9 + surge_bonus),
		36,
		MAX_GUESTS
	)
	var spawn_interval: float = 0.75 if surge_active else 2.5
	_spawn_timer += eff_dt
	if _spawn_timer >= spawn_interval and guests.size() < desired_guests:
		_spawn_timer = 0.0
		_spawn_guest(false)
		if surge_active and not guests.is_empty():
			_assign_next_goal(guests[guests.size() - 1], night_factor, true)
		revenue_generated.emit(12.0, "Park Admission")

	var sum_adr: float = 0.0
	var sum_flw: float = 0.0
	var sum_cmf: float = 0.0
	var sum_str: float = 0.0

	for g in guests:
		g["hunger"] = clampf(float(g["hunger"]) + eff_dt * 0.45, 0.0, 100.0)
		g["energy"] = clampf(float(g["energy"]) - eff_dt * 0.22, 15.0, 100.0)

		if float(g["wait_timer"]) > 0.0:
			g["wait_timer"] = maxf(0.0, float(g["wait_timer"]) - eff_dt)
			(g["leg_l"] as Node3D).rotation.x = 0.0
			(g["leg_r"] as Node3D).rotation.x = 0.0
			# Subtle excited bobbing while standing in a ride stanchion queue
			if bool(g.get("in_queue", false)):
				var ph_q: float = float(g["stride_phase"]) + eff_dt * 3.0
				g["stride_phase"] = ph_q
				var qroot: Node3D = g["root"]
				var base_p: Vector3 = g["pos"]
				qroot.position.y = base_p.y + absf(sin(ph_q)) * 0.06
			if float(g["wait_timer"]) <= 0.0:
				g["in_queue"] = false
				_assign_next_goal(g, night_factor, surge_active)
		else:
			var pos: Vector3 = g["pos"]
			var tgt: Vector3 = g["target"]
			var to_t := Vector3(tgt.x - pos.x, 0.0, tgt.z - pos.z)
			var dist: float = to_t.length()
			if dist < 0.72:
				_on_reached_goal(g, night_factor)
			else:
				var dir: Vector3 = to_t / dist
				var walk_spd: float = float(g["speed"]) * (1.22 if surge_active and str(g["intent"]) != "walk" else 1.0)
				pos += dir * walk_spd * eff_dt
				pos.y = _terrain.get_terrain_height(pos.x, pos.z) + 0.1
				g["pos"] = pos
				var root: Node3D = g["root"]
				root.position = pos
				root.rotation.y = atan2(dir.x, dir.z)

				# Articulated leg walking stride
				var ph: float = float(g["stride_phase"]) + eff_dt * walk_spd * 3.8
				g["stride_phase"] = ph
				(g["leg_l"] as Node3D).rotation.x = sin(ph) * 0.52
				(g["leg_r"] as Node3D).rotation.x = -sin(ph) * 0.52

		# Night lighting scenic boost to Guest Flow!
		var night_bonus: float = night_factor * clampf(_park_builder.scenic_score * 0.14, 0.0, 12.0)
		sum_adr += float(g["adrenaline"])
		sum_flw += clampf(float(g["flow"]) + night_bonus, 0.0, 100.0)
		sum_cmf += float(g["comfort"])
		sum_str += float(g["strain"])

	if not guests.is_empty():
		var inv: float = 1.0 / float(guests.size())
		avg_adrenaline = sum_adr * inv
		avg_flow = sum_flw * inv
		avg_comfort = sum_cmf * inv
		avg_strain = sum_str * inv

	# Periodically emit readable live Guest Thoughts to the Park Feed
	_thought_timer -= eff_dt
	if _thought_timer <= 0.0:
		_thought_timer = _rng.randf_range(5.5, 9.0)
		_emit_live_thought(night_factor)


func _assign_next_goal(g: Dictionary, _night_factor: float, prefer_thrill: bool = false) -> void:
	var roll: float = _rng.randf()
	# Hungry guests seek Bistro Terrace (unless actively surging for thrills)
	if not prefer_thrill and float(g["hunger"]) > 55.0 and not _park_builder.pavilions.is_empty():
		var pav: Dictionary = _park_builder.pavilions[_rng.randi() % _park_builder.pavilions.size()]
		g["intent"] = "pavilion"
		g["intent_id"] = int(pav["id"])
		g["in_queue"] = false
		g["target"] = (pav["pos"] as Vector3) + Vector3(_rng.randf_range(-3.0, 3.0), 0.1, 3.8)
		return

	var coaster_chance: float = 0.56 if prefer_thrill else 0.42
	var flat_chance: float = 0.88 if prefer_thrill else 0.72

	# Thrill-seekers head to an open coaster's visible stanchion queue line
	if roll < coaster_chance and not _coaster_system.coasters.is_empty():
		var c: Dictionary = _coaster_system.coasters[_rng.randi() % _coaster_system.coasters.size()]
		if bool(c["is_closed"]) and int(c["state"]) == CoasterSystem.STATE_OPEN:
			var st_pos: Vector3 = c["station_pos"]
			var fallback := Vector3(st_pos.x + _rng.randf_range(-2.5, 2.5), _terrain.get_terrain_height(st_pos.x, st_pos.z + 4.5), st_pos.z + 4.5)
			var slots: Array = c.get("queue_slots", [])
			g["intent"] = "coaster"
			g["intent_id"] = int(c["id"])
			g["target"] = _pick_queue_slot("coaster_%d" % int(c["id"]), slots, fallback)
			return

	# Or join a flat ride's visible stanchion queue line
	if roll < flat_chance and not _park_builder.attractions.is_empty():
		var attr: Dictionary = _park_builder.attractions[_rng.randi() % _park_builder.attractions.size()]
		var apos: Vector3 = attr["pos"]
		var fallback_f: Vector3 = apos + Vector3(_rng.randf_range(-3.0, 3.0), 0.1, 5.2)
		var qslots: Array = attr.get("queue_slots", [])
		g["intent"] = "flat"
		g["intent_id"] = int(attr["id"])
		g["target"] = _pick_queue_slot("flat_%d" % int(attr["id"]), qslots, fallback_f)
		return

	# Otherwise stroll the promenade (including admiring the stone water fountain)
	g["intent"] = "walk"
	g["intent_id"] = -1
	g["in_queue"] = false
	g["target"] = _pick_next_target()


func _on_reached_goal(g: Dictionary, _night_factor: float) -> void:
	var intent: String = str(g["intent"])
	if intent == "coaster":
		var c: Dictionary = _coaster_system.get_coaster(int(g["intent_id"]))
		if not c.is_empty() and int(c["state"]) == CoasterSystem.STATE_OPEN:
			var price: float = float(c["ticket_price"])
			if float(g["cash"]) >= price:
				g["cash"] = float(g["cash"]) - price
				revenue_generated.emit(price, str(c["name"]))
				var st: Dictionary = c["stats"]
				g["adrenaline"] = lerpf(float(g["adrenaline"]), float(st["adrenaline"]), 0.6)
				g["flow"] = lerpf(float(g["flow"]), float(st["flow"]), 0.6)
				g["comfort"] = lerpf(float(g["comfort"]), float(st["comfort"]), 0.5)
				g["strain"] = lerpf(float(g["strain"]), float(st["motion_strain"]), 0.5)
		g["in_queue"] = true
		g["wait_timer"] = _rng.randf_range(4.2, 7.8) if surge_active else _rng.randf_range(3.0, 5.2)
	elif intent == "flat":
		for attr in _park_builder.attractions:
			if int(attr["id"]) == int(g["intent_id"]):
				var price: float = float(attr["ticket_price"])
				if float(g["cash"]) >= price:
					g["cash"] = float(g["cash"]) - price
					revenue_generated.emit(price, str(attr["name"]))
					g["adrenaline"] = lerpf(float(g["adrenaline"]), float(attr["adrenaline"]), 0.5)
					g["flow"] = lerpf(float(g["flow"]), float(attr["flow"]), 0.5)
				break
		g["in_queue"] = true
		g["wait_timer"] = _rng.randf_range(4.0, 7.2) if surge_active else _rng.randf_range(2.8, 4.8)
	elif intent == "pavilion":
		for pav in _park_builder.pavilions:
			if int(pav["id"]) == int(g["intent_id"]):
				var price: float = float(pav["price"])
				if float(g["cash"]) >= price:
					g["cash"] = float(g["cash"]) - price
					revenue_generated.emit(price, str(pav["name"]))
				g["hunger"] = maxf(0.0, float(g["hunger"]) - 55.0)
				g["comfort"] = minf(98.0, float(g["comfort"]) + 18.0)
				g["energy"] = minf(100.0, float(g["energy"]) + 25.0)
				break
		g["in_queue"] = false
		g["wait_timer"] = _rng.randf_range(1.8, 3.2)
	else:
		g["in_queue"] = false
		g["wait_timer"] = _rng.randf_range(0.5, 1.8)


func _emit_live_thought(night_factor: float) -> void:
	var unsafe_coasters: Array[String] = []
	for c in _coaster_system.coasters:
		if bool(c["is_closed"]) and int(c["state"]) != CoasterSystem.STATE_CLOSED and bool(c["stats"]["unsafe"]):
			unsafe_coasters.append(str(c["name"]))

	var has_unsafe: bool = not unsafe_coasters.is_empty()
	var pool: Array[String] = [
		"Watching the sunset beside the stone water fountain on Solstice Ridge is pure magic.",
		"The Gyro Pendulum gave me a serious adrenaline rush!",
		"Grabbing an espresso at Bistro Terrace before my next coaster lap.",
		"The coastal steel-and-timber architecture here feels like an alpine resort.",
	]
	if surge_active:
		pool.append("The Thrill Seekers Rush has the Valkyrie Arc queue packed with energy!")
		pool.append("Everyone's lining up for the thrill rides — love this crowd atmosphere!")
	if not has_unsafe:
		pool.append("Valkyrie Arc's cliffside plunge over the ocean cove is unforgettable!")
		pool.append("The banking on Valkyrie Arc feels silky smooth — zero lateral rattle.")
	else:
		for cname in unsafe_coasters:
			pool.append("Whoa — %s pulls intense unsafe G-forces on that corner!" % cname)
			pool.append("My neck felt heavy on %s — needs smoother banking or wider curves." % cname)

	if night_factor > 0.5:
		pool.append("The glowing underwater cyan and warm fountain LEDs at night look breathtaking!")
		pool.append("Night rides on Solstice Ridge hit a whole new level of flow.")

	park_thought_posted.emit(pool[_rng.randi() % pool.size()])
