class_name CoasterTrain
extends Node3D

## Articulated multi-car hypercoaster train following exact Curve3D arc-length offsets
## behind the lead car, with smooth pitch/yaw/roll, animated spinning bogie wheels,
## sculpted aerodynamic nose cone, safety lap bars, visible seated riders (raising arms
## enthusiastically on steep drops and negative-G airtime!), and Front-Row POV Anchor.

const CAR_SPACING: float = 2.65

var car_count: int = 5
var cars: Array[Node3D] = []
var wheel_nodes: Array[Node3D] = []
var rider_arms: Array[Dictionary] = []
var front_riders_root: Node3D
var pov_anchor: Marker3D
var lead_car: Node3D

var _wheel_spin: float = 0.0
var _arm_raise_blend: float = 0.0
var _cheer_time: float = 0.0


func build(num_cars: int, body_color: Color, accent_color: Color, mats: ProceduralMaterials) -> void:
	for c in get_children():
		c.queue_free()
	cars.clear()
	wheel_nodes.clear()
	rider_arms.clear()
	front_riders_root = null

	car_count = clampi(num_cars, 3, 7)

	var shell_mat := StandardMaterial3D.new()
	shell_mat.albedo_color = body_color
	shell_mat.metallic = 0.72
	shell_mat.roughness = 0.18

	var accent_mat := StandardMaterial3D.new()
	accent_mat.albedo_color = accent_color
	accent_mat.metallic = 0.45
	accent_mat.roughness = 0.25

	var seat_mat := StandardMaterial3D.new()
	seat_mat.albedo_color = Color(0.11, 0.13, 0.16)
	seat_mat.roughness = 0.75

	var wheel_mat := StandardMaterial3D.new()
	wheel_mat.albedo_color = Color(0.18, 0.20, 0.23)
	wheel_mat.metallic = 0.65
	wheel_mat.roughness = 0.35

	var rider_colors: Array[Color] = [
		Color(0.20, 0.58, 0.92),
		Color(0.92, 0.34, 0.24),
		Color(0.20, 0.76, 0.54),
		Color(0.96, 0.76, 0.20),
		Color(0.72, 0.36, 0.84),
		Color(0.92, 0.94, 0.96),
		Color(0.95, 0.48, 0.18),
		Color(0.26, 0.80, 0.86),
	]
	var hair_colors: Array[Color] = [
		Color(0.14, 0.11, 0.09),
		Color(0.32, 0.21, 0.12),
		Color(0.58, 0.42, 0.22),
		Color(0.22, 0.14, 0.12),
	]

	for i in range(car_count):
		var car := Node3D.new()
		car.name = "Car_%d" % i
		add_child(car)
		cars.append(car)

		# Sleek fiberglass body tub
		var tub := MeshInstance3D.new()
		var tbox := BoxMesh.new()
		tbox.size = Vector3(1.52, 0.62, 2.15)
		tub.mesh = tbox
		tub.material_override = shell_mat
		tub.position = Vector3(0.0, 0.46, 0.0)
		car.add_child(tub)

		# Racing stripe / accent trim along sides
		var stripe := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(1.58, 0.14, 2.05)
		stripe.mesh = sbox
		stripe.material_override = accent_mat
		stripe.position = Vector3(0.0, 0.54, 0.0)
		car.add_child(stripe)

		# Seat backrest & dark interior
		var seat_back := MeshInstance3D.new()
		var bmesh := BoxMesh.new()
		bmesh.size = Vector3(1.32, 0.72, 0.24)
		seat_back.mesh = bmesh
		seat_back.material_override = seat_mat
		seat_back.position = Vector3(0.0, 0.88, 0.72)
		car.add_child(seat_back)

		# Safety lap bar across riders (visible in Front-Row POV!)
		var lap_bar := MeshInstance3D.new()
		var lbmesh := CylinderMesh.new()
		lbmesh.top_radius = 0.045
		lbmesh.bottom_radius = 0.045
		lbmesh.height = 1.24
		lbmesh.radial_segments = 8
		lap_bar.mesh = lbmesh
		lap_bar.material_override = accent_mat
		lap_bar.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		lap_bar.position = Vector3(0.0, 0.96, -0.32)
		car.add_child(lap_bar)

		# Sculpted aerodynamic nose cone & headlights on lead car
		if i == 0:
			lead_car = car
			var nose := MeshInstance3D.new()
			var nmesh := PrismMesh.new()
			nmesh.size = Vector3(1.48, 0.95, 0.60)
			nose.mesh = nmesh
			nose.material_override = shell_mat
			nose.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			nose.position = Vector3(0.0, 0.48, -1.52)
			car.add_child(nose)

			# Glowing front LED headlight bar
			var head_led := MeshInstance3D.new()
			var hbox := BoxMesh.new()
			hbox.size = Vector3(0.95, 0.12, 0.12)
			head_led.mesh = hbox
			head_led.material_override = mats.station_light_mat
			head_led.position = Vector3(0.0, 0.52, -1.78)
			car.add_child(head_led)

			# Front-row POV Camera Anchor looking over sculpted nose cone & lap bar
			pov_anchor = Marker3D.new()
			pov_anchor.name = "POVAnchor"
			pov_anchor.position = Vector3(0.0, 1.48, 0.18)
			car.add_child(pov_anchor)

		# Rear glowing tail LEDs on last car
		if i == car_count - 1:
			var tail_led := MeshInstance3D.new()
			var tlbox := BoxMesh.new()
			tlbox.size = Vector3(1.1, 0.12, 0.10)
			tail_led.mesh = tlbox
			tail_led.material_override = mats.track_led_mat
			tail_led.position = Vector3(0.0, 0.56, 1.09)
			car.add_child(tail_led)

		# Animated bogie wheel assemblies (left/right running wheels)
		for side in [-1.0, 1.0]:
			for z_w in [-0.68, 0.68]:
				var wheel := MeshInstance3D.new()
				var wmesh := CylinderMesh.new()
				wmesh.top_radius = 0.16
				wmesh.bottom_radius = 0.16
				wmesh.height = 0.12
				wmesh.radial_segments = 8
				wheel.mesh = wmesh
				wheel.material_override = wheel_mat
				wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
				wheel.position = Vector3(side * 0.62, 0.14, z_w)
				car.add_child(wheel)
				wheel_nodes.append(wheel)

		# 2 visible seated riders per car; car 0 riders sit under front_riders_root so POV hides them cleanly
		var rider_parent: Node3D = car
		if i == 0:
			front_riders_root = Node3D.new()
			front_riders_root.name = "FrontCarRiders"
			car.add_child(front_riders_root)
			rider_parent = front_riders_root

		for seat_idx in range(2):
			var seat_x: float = -0.36 if seat_idx == 0 else 0.36
			var c_idx: int = (i * 2 + seat_idx) % rider_colors.size()
			var h_idx: int = (i * 3 + seat_idx) % hair_colors.size()
			var phase_off: float = float(i * 2 + seat_idx) * 0.72
			_add_seated_rider(rider_parent, Vector3(seat_x, 0.64, 0.22), rider_colors[c_idx], hair_colors[h_idx], phase_off)


func _add_seated_rider(parent: Node3D, base_pos: Vector3, shirt_color: Color, hair_color: Color, phase_off: float) -> void:
	var rider := Node3D.new()
	rider.position = base_pos
	parent.add_child(rider)

	var shirt_mat := StandardMaterial3D.new()
	shirt_mat.albedo_color = shirt_color
	shirt_mat.roughness = 0.62

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.86, 0.68, 0.55)
	skin_mat.roughness = 0.6

	var hair_mat := StandardMaterial3D.new()
	hair_mat.albedo_color = hair_color
	hair_mat.roughness = 0.78

	# Torso
	var torso := MeshInstance3D.new()
	var tmesh := BoxMesh.new()
	tmesh.size = Vector3(0.36, 0.48, 0.24)
	torso.mesh = tmesh
	torso.material_override = shirt_mat
	torso.position = Vector3(0.0, 0.30, 0.0)
	rider.add_child(torso)

	# Head + Hair cap
	var head := MeshInstance3D.new()
	var hmesh := SphereMesh.new()
	hmesh.radius = 0.15
	hmesh.height = 0.30
	hmesh.radial_segments = 8
	hmesh.rings = 5
	head.mesh = hmesh
	head.material_override = skin_mat
	head.position = Vector3(0.0, 0.69, 0.0)
	rider.add_child(head)

	var hair := MeshInstance3D.new()
	var hair_m := SphereMesh.new()
	hair_m.radius = 0.158
	hair_m.height = 0.22
	hair_m.radial_segments = 8
	hair_m.rings = 4
	hair.mesh = hair_m
	hair.material_override = hair_mat
	hair.position = Vector3(0.0, 0.74, 0.02)
	rider.add_child(hair)

	# Articulated shoulder pivot that raises both arms excitedly during drops & negative-G airtime!
	var arms_pivot := Node3D.new()
	arms_pivot.position = Vector3(0.0, 0.50, 0.0)
	rider.add_child(arms_pivot)
	rider_arms.append({"pivot": arms_pivot, "phase": phase_off})

	for s in [-1.0, 1.0]:
		var arm := MeshInstance3D.new()
		var amesh := BoxMesh.new()
		amesh.size = Vector3(0.11, 0.44, 0.11)
		arm.mesh = amesh
		arm.material_override = shirt_mat
		arm.position = Vector3(s * 0.24, -0.18, -0.05)
		arm.rotation_degrees.z = s * 10.0
		arms_pivot.add_child(arm)

		var hand := MeshInstance3D.new()
		var hdm := SphereMesh.new()
		hdm.radius = 0.06
		hdm.height = 0.12
		hdm.radial_segments = 6
		hdm.rings = 4
		hand.mesh = hdm
		hand.material_override = skin_mat
		hand.position = Vector3(s * 0.26, -0.42, -0.06)
		arms_pivot.add_child(hand)


func set_pov_mode(in_pov: bool) -> void:
	## Hides front-car riders during Front-Row POV so camera view over the nose cone stays 100% clear.
	if front_riders_root != null and is_instance_valid(front_riders_root):
		front_riders_root.visible = not in_pov


func update_along_curve(
	curve: Curve3D,
	nodes: Array,
	node_offsets: PackedFloat32Array,
	is_closed: bool,
	lead_dist: float,
	speed_ms: float,
	vert_g: float,
	dt: float
) -> void:
	var total_len: float = curve.get_baked_length()
	if total_len < 1.0 or cars.is_empty():
		return

	_wheel_spin += (speed_ms / 0.16) * dt
	_cheer_time += dt * 7.5

	var lead_fwd_y: float = 0.0
	for i in range(cars.size()):
		var car_s: float = lead_dist - float(i) * CAR_SPACING
		if is_closed:
			car_s = fposmod(car_s, total_len)
		else:
			car_s = clampf(car_s, 0.0, total_len)

		var f: Dictionary = TrackMeshBuilder.sample_frame(curve, nodes, node_offsets, is_closed, car_s)
		var pos: Vector3 = f["pos"]
		var fwd: Vector3 = f["forward"]
		var right: Vector3 = f["right"]
		var up: Vector3 = f["up"]
		if i == 0:
			lead_fwd_y = fwd.y

		# Godot forward is -Z, so Z = -fwd, X = right, Y = up
		var basis := Basis(right, up, -fwd).orthonormalized()
		cars[i].transform = Transform3D(basis, pos)

	# Raise rider arms excitedly during steep drops (pitching downward), negative-G / airtime, or high-speed crests
	var is_steep_drop: bool = (lead_fwd_y < -0.22 and speed_ms > 8.5)
	var is_airtime: bool = (vert_g < 0.62 and speed_ms > 6.0)
	var is_thrill_crest: bool = (speed_ms > 20.5 and vert_g < 1.38)
	var target_raise: float = 1.0 if (is_steep_drop or is_airtime or is_thrill_crest) else 0.0
	_arm_raise_blend = lerpf(_arm_raise_blend, target_raise, minf(dt * 7.0, 1.0))

	for w in wheel_nodes:
		w.rotation.x = _wheel_spin

	for entry in rider_arms:
		var ap: Node3D = entry["pivot"]
		var ph: float = float(entry["phase"])
		var wave: float = sin(_cheer_time + ph) * 0.16 * _arm_raise_blend
		ap.rotation.x = lerpf(0.24, -2.72, _arm_raise_blend) + wave
		ap.rotation.z = cos(_cheer_time * 0.7 + ph) * 0.08 * _arm_raise_blend
