class_name CameraController
extends Node3D

## Controls all 3 camera modes in APEX KINETIC:
## 1. Architect Drone Camera: smooth damped WASD pan, right-click drag orbit,
##    middle-click drag pan, scroll wheel zoom with natural pitch curve, Q/E rotation,
##    plus touch drag pan & pinch zoom.
## 2. First-Person Front-Row Coaster POV Camera: snaps into lead car's POVAnchor with
##    physics-driven head sway/banking inertia, speed-scaled FOV, and subtle high-G shake.
## 3. Cinematic Follow-Train Camera: smooth orbiting chase around the moving train.

signal mode_changed(mode: int)

const MODE_DRONE: int = 0
const MODE_POV: int = 1
const MODE_FOLLOW: int = 2

var camera: Camera3D
var mode: int = MODE_DRONE
var target_coaster_id: int = -1

# Drone camera state (starts framing Valkyrie Arc sweeping over the sunlit ocean cliffs)
var pivot_pos := Vector3(16.0, 14.0, 6.0)
var target_pivot := Vector3(16.0, 14.0, 6.0)
var yaw_deg: float = -42.0
var target_yaw_deg: float = -42.0
var pitch_deg: float = -24.0
var target_pitch_deg: float = -24.0
var distance: float = 68.0
var target_distance: float = 68.0

var _is_orbiting: bool = false
var _is_panning: bool = false
var _follow_angle: float = 0.5
var _sway_roll: float = 0.0
var _sway_pitch: float = 0.0
var _shake_time: float = 0.0
var _touch_points: Dictionary = {}
var _prev_pinch_dist: float = 0.0

var _coaster_system: CoasterSystem
var _terrain: TerrainOcean


func setup(coaster_system: CoasterSystem, terrain: TerrainOcean) -> void:
	_coaster_system = coaster_system
	_terrain = terrain

	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.fov = 56.0
	camera.near = 0.2
	camera.far = 650.0
	camera.current = true
	add_child(camera)

	_apply_drone_transform(1.0)


func enter_drone_mode() -> void:
	mode = MODE_DRONE
	camera.fov = 56.0
	mode_changed.emit(mode)


func enter_pov_mode(cid: int) -> void:
	target_coaster_id = cid
	mode = MODE_POV
	mode_changed.emit(mode)


func enter_follow_mode(cid: int) -> void:
	target_coaster_id = cid
	mode = MODE_FOLLOW
	camera.fov = 58.0
	mode_changed.emit(mode)


func focus_on_point(world_pos: Vector3, zoom_dist: float = 54.0) -> void:
	enter_drone_mode()
	target_pivot = Vector3(world_pos.x, maxf(world_pos.y, 10.0), world_pos.z)
	target_distance = clampf(zoom_dist, 18.0, 145.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if mode != MODE_DRONE:
			enter_drone_mode()
			return

	if mode != MODE_DRONE:
		if mode == MODE_FOLLOW and event is InputEventMouseMotion and _is_orbiting:
			_follow_angle -= event.relative.x * 0.008
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
			_is_orbiting = event.pressed
		return

	# Mouse orbit / pan / zoom
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_is_orbiting = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_is_panning = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			target_distance = clampf(target_distance * 0.88, 16.0, 155.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			target_distance = clampf(target_distance * 1.12, 16.0, 155.0)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _is_orbiting:
			target_yaw_deg -= mm.relative.x * 0.28
			target_pitch_deg = clampf(target_pitch_deg - mm.relative.y * 0.22, -72.0, -8.0)
		elif _is_panning:
			_pan_screen_delta(mm.relative)
	# Direct touch pan & pinch-zoom for mobile-ready play
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touch_points[st.index] = st.position
		else:
			_touch_points.erase(st.index)
		_prev_pinch_dist = 0.0
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touch_points[sd.index] = sd.position
		if _touch_points.size() == 1:
			_pan_screen_delta(sd.relative)
		elif _touch_points.size() == 2:
			var pts: Array = _touch_points.values()
			var d: float = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
			if _prev_pinch_dist > 1.0:
				var ratio: float = _prev_pinch_dist / maxf(d, 1.0)
				target_distance = clampf(target_distance * ratio, 16.0, 155.0)
			_prev_pinch_dist = d


func _pan_screen_delta(rel: Vector2) -> void:
	var scale_f: float = distance * 0.0022
	var yaw_rad: float = deg_to_rad(yaw_deg)
	var right := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))
	var fwd := Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))
	target_pivot += (-right * rel.x + fwd * rel.y) * scale_f
	target_pivot.x = clampf(target_pivot.x, -95.0, 95.0)
	target_pivot.z = clampf(target_pivot.z, -90.0, 95.0)


func tick_camera(dt: float) -> void:
	if mode == MODE_DRONE:
		_tick_drone(dt)
	elif mode == MODE_POV:
		_tick_pov(dt)
	elif mode == MODE_FOLLOW:
		_tick_follow(dt)


func _tick_drone(dt: float) -> void:
	var move_x: float = 0.0
	var move_z: float = 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move_z += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move_z -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move_x += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move_x -= 1.0
	if Input.is_key_pressed(KEY_Q):
		target_yaw_deg += 65.0 * dt
	if Input.is_key_pressed(KEY_E):
		target_yaw_deg -= 65.0 * dt

	if absf(move_x) > 0.01 or absf(move_z) > 0.01:
		var pan_spd: float = clampf(distance * 0.72, 18.0, 82.0) * dt
		var yaw_rad: float = deg_to_rad(yaw_deg)
		var right := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))
		var fwd := Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))
		target_pivot += (right * move_x + fwd * move_z).normalized() * pan_spd
		target_pivot.x = clampf(target_pivot.x, -95.0, 95.0)
		target_pivot.z = clampf(target_pivot.z, -90.0, 95.0)

	# Keep pivot smoothly hovering near terrain elevation
	var ground_y: float = maxf(_terrain.get_terrain_height(target_pivot.x, target_pivot.z), 4.0)
	target_pivot.y = lerpf(target_pivot.y, ground_y + 2.0, minf(dt * 4.0, 1.0))

	var damp: float = minf(dt * 8.5, 1.0)
	pivot_pos = pivot_pos.lerp(target_pivot, damp)
	yaw_deg = lerpf(yaw_deg, target_yaw_deg, damp)
	pitch_deg = lerpf(pitch_deg, target_pitch_deg, damp)
	distance = lerpf(distance, target_distance, damp)

	_apply_drone_transform(damp)


func _apply_drone_transform(_damp: float) -> void:
	var yaw_r: float = deg_to_rad(yaw_deg)
	var pitch_r: float = deg_to_rad(pitch_deg)
	# Pitch curve flattens slightly when zoomed in close for cinematic architecture framing
	var zoom_pitch_bias: float = lerpf(6.0, -6.0, clampf((distance - 18.0) / 110.0, 0.0, 1.0))
	var eff_pitch: float = clampf(pitch_r + deg_to_rad(zoom_pitch_bias), deg_to_rad(-76.0), deg_to_rad(-7.0))

	var offset := Vector3(
		sin(yaw_r) * cos(eff_pitch),
		-sin(eff_pitch),
		cos(yaw_r) * cos(eff_pitch)
	) * distance

	var cam_pos: Vector3 = pivot_pos + offset
	var min_cam_y: float = maxf(_terrain.get_terrain_height(cam_pos.x, cam_pos.z) + 2.2, 3.0)
	cam_pos.y = maxf(cam_pos.y, min_cam_y)

	camera.global_position = cam_pos
	camera.look_at(pivot_pos, Vector3.UP)


func _tick_pov(dt: float) -> void:
	var anchor: Marker3D = _coaster_system.get_lead_train_pov_anchor(target_coaster_id)
	if anchor == null or not anchor.is_inside_tree():
		enter_drone_mode()
		return

	var telem: Dictionary = _coaster_system.get_lead_train_live_telemetry(target_coaster_id)
	var speed_ms: float = float(telem.get("speed_ms", 0.0))
	var vert_g: float = float(telem.get("vert_g", 1.0))
	var lat_g: float = float(telem.get("lat_g", 0.0))

	# Physics-driven head sway / banking inertia
	_sway_roll = lerpf(_sway_roll, clampf(-lat_g * 0.06, -0.14, 0.14), minf(dt * 7.0, 1.0))
	_sway_pitch = lerpf(_sway_pitch, clampf((1.0 - vert_g) * 0.025, -0.09, 0.09), minf(dt * 7.0, 1.0))

	# Subtle high-G & high-speed camera shake
	_shake_time += dt * 28.0
	var g_stress: float = maxf(0.0, vert_g - 2.6) * 0.014 + smoothstep(18.0, 38.0, speed_ms) * 0.012
	var shake_off := Vector3(
		sin(_shake_time * 1.7) * g_stress,
		cos(_shake_time * 2.3) * g_stress,
		0.0
	)

	var xf: Transform3D = anchor.global_transform
	var sway_basis := Basis.from_euler(Vector3(_sway_pitch, 0.0, _sway_roll))
	camera.global_transform = Transform3D(xf.basis * sway_basis, xf.origin + xf.basis * shake_off)

	# Speed-scaled FOV widening (68 deg -> 94 deg at hypercoaster speeds)
	var target_fov: float = lerpf(68.0, 94.0, clampf(speed_ms / 36.0, 0.0, 1.0))
	camera.fov = lerpf(camera.fov, target_fov, minf(dt * 5.0, 1.0))


func _tick_follow(dt: float) -> void:
	var telem: Dictionary = _coaster_system.get_lead_train_live_telemetry(target_coaster_id)
	if telem.is_empty():
		enter_drone_mode()
		return
	var train_pos: Vector3 = telem["pos"]
	_follow_angle += dt * 0.32
	var cam_target: Vector3 = train_pos + Vector3(cos(_follow_angle) * 20.0, 8.5, sin(_follow_angle) * 20.0)
	cam_target.y = maxf(cam_target.y, _terrain.get_terrain_height(cam_target.x, cam_target.z) + 3.5)
	camera.global_position = camera.global_position.lerp(cam_target, minf(dt * 5.5, 1.0))
	camera.look_at(train_pos + Vector3(0.0, 1.2, 0.0), Vector3.UP)


func screen_to_terrain_point(screen_pos: Vector2) -> Dictionary:
	## Ray-marches camera ray against TerrainOcean heightfield for exact placement with zero physics-collider overhead.
	var origin: Vector3 = camera.project_ray_origin(screen_pos)
	var dir: Vector3 = camera.project_ray_normal(screen_pos)
	if dir.y >= -0.01:
		return {"hit": false}

	var t: float = 2.0
	var prev_above: bool = true
	while t < 260.0:
		var p: Vector3 = origin + dir * t
		var h: float = _terrain.get_terrain_height(p.x, p.z)
		if p.y <= h and prev_above:
			# Binary refine intersection
			var lo: float = t - 2.0
			var hi: float = t
			for _k in range(6):
				var mid: float = (lo + hi) * 0.5
				var pm: Vector3 = origin + dir * mid
				if pm.y <= _terrain.get_terrain_height(pm.x, pm.z):
					hi = mid
				else:
					lo = mid
			var hit_p: Vector3 = origin + dir * hi
			hit_p.y = _terrain.get_terrain_height(hit_p.x, hit_p.z)
			return {"hit": true, "pos": hit_p}
		prev_above = (p.y > h)
		t += 2.0
	return {"hit": false}
