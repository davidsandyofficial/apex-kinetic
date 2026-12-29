class_name MainPark
extends Node3D

## Root orchestrator for APEX KINETIC on Solstice Ridge.
## Connects TerrainOcean, LightingRig, CoasterSystem, ParkBuilder, GuestManager,
## EconomyManager, CameraController, AudioSynth, ParkHUD, and Park Save/Load persistence.

const SAVE_KEY: String = "park_save_v1"
const LOCAL_SAVE_PATH: String = "user://apex_kinetic_park.json"

@onready var terrain_ocean: TerrainOcean = $TerrainOcean
@onready var lighting_rig: LightingRig = $LightingRig
@onready var coaster_system: CoasterSystem = $CoasterSystem
@onready var park_builder: ParkBuilder = $ParkBuilder
@onready var guest_manager: GuestManager = $GuestManager
@onready var economy_manager: EconomyManager = $EconomyManager
@onready var camera_controller: CameraController = $CameraController
@onready var audio_synth: AudioSynth = $AudioSynth
@onready var hud: ParkHUD = $HUD

var mats: ProceduralMaterials
var sim_speed: float = 1.0
var _hud_accum: float = 0.0
var _is_initialized: bool = false
var _unsub_auto_save: Callable


func _ready() -> void:
	_run_phased_startup()


func _exit_tree() -> void:
	if _unsub_auto_save.is_valid():
		_unsub_auto_save.call()


func _run_phased_startup() -> void:
	## Staggers heavy procedural textures, terrain/MultiMesh scenery, and track meshes
	## across multiple frames under a lightweight loading fade-in overlay to avoid
	## any initial single-frame browser stall.
	hud.set_loading_progress(0.08, "Synthesizing PBR surface noise...")
	await get_tree().process_frame
	if not is_inside_tree():
		return

	mats = ProceduralMaterials.new(true)
	mats.build_step_noise()
	hud.set_loading_progress(0.20, "Crafting cobblestone & architectural pavers...")
	await get_tree().process_frame
	if not is_inside_tree():
		return

	mats.build_step_pavers()
	hud.set_loading_progress(0.32, "Finishing timber soffits & metallic shaders...")
	await get_tree().process_frame
	if not is_inside_tree():
		return

	mats.build_step_timber_and_materials()
	# Set up LightingRig BEFORE adding 3D meshes so WebGL2 compiles each shadowed shader once
	lighting_rig.setup(mats, terrain_ocean)
	hud.set_loading_progress(0.45, "Sculpting Solstice Ridge cliffs & ocean cove...")
	await get_tree().process_frame
	if not is_inside_tree():
		return

	terrain_ocean.begin_build(mats)
	terrain_ocean.build_step_terrain_and_ocean()
	lighting_rig.set_time_of_day(lighting_rig.current_hour)
	hud.set_loading_progress(0.58, "Planting coastal conifers & granite boulders...")
	await get_tree().process_frame
	if not is_inside_tree():
		return

	terrain_ocean.build_step_pines_and_boulders()
	hud.set_loading_progress(0.68, "Scattering wild coastal grass & shrubs...")
	await get_tree().process_frame
	if not is_inside_tree():
		return

	terrain_ocean.build_step_grass_shrubs_and_arch()
	hud.set_loading_progress(0.78, "Engineering Valkyrie Arc hypercoaster...")
	await get_tree().process_frame
	if not is_inside_tree():
		return

	coaster_system.setup(mats, terrain_ocean)
	hud.set_loading_progress(0.88, "Building Solstice Ridge promenade & attractions...")
	await get_tree().process_frame
	if not is_inside_tree():
		return

	park_builder.setup(mats, terrain_ocean)
	park_builder.set_night_factor(lighting_rig.get_night_factor())
	hud.set_loading_progress(0.95, "Welcoming resort guests...")
	await get_tree().process_frame
	if not is_inside_tree():
		return

	guest_manager.setup(terrain_ocean, park_builder, coaster_system)
	camera_controller.setup(coaster_system, terrain_ocean)
	hud.setup(coaster_system)
	_connect_signals()
	_register_auto_save()

	hud.set_loading_progress(1.0, "Opening Solstice Ridge Resort...")
	_is_initialized = true
	hud.add_park_thought("Welcome to Solstice Ridge! Valkyrie Arc is live over the sunlit ocean cove.")
	hud.update_hud_state(0.016, economy_manager, guest_manager, lighting_rig, coaster_system, camera_controller.mode)
	await get_tree().process_frame
	if not is_inside_tree():
		return
	hud.fade_out_loading_overlay()


func _connect_signals() -> void:
	# Economy & Guest feedback
	guest_manager.revenue_generated.connect(func(amt: float, _src: String) -> void:
		economy_manager.add_revenue(amt)
	)
	guest_manager.park_thought_posted.connect(func(thought: String) -> void:
		hud.add_park_thought(thought)
	)
	guest_manager.crowd_surge_changed.connect(func(active: bool, headline: String) -> void:
		hud.set_rush_active(active, headline)
		if active:
			audio_synth.play_cash_chime()
	)
	economy_manager.milestone_completed.connect(func(title: String, reward: float) -> void:
		audio_synth.play_cash_chime()
		hud.show_toast("MILESTONE UNLOCKED: %s  (+$%d)" % [title, int(reward)], 4.5)
	)

	# Lighting updates (sync promenade fountain underwater lights)
	lighting_rig.time_of_day_changed.connect(func(_hour: float, night_factor: float) -> void:
		park_builder.set_night_factor(night_factor)
	)

	# Coaster system updates
	coaster_system.coasters_changed.connect(func() -> void:
		hud.refresh_coaster_list()
	)
	coaster_system.builder_state_changed.connect(func(is_b: bool) -> void:
		hud.on_builder_state_changed(is_b)
	)

	# Camera mode changes (also toggle front-car riders so Front-Row POV stays unobstructed)
	camera_controller.mode_changed.connect(func(m: int) -> void:
		hud.set_camera_mode_ui(m)
		coaster_system.set_pov_coaster(camera_controller.target_coaster_id, m == CameraController.MODE_POV)
	)

	# HUD signals
	hud.sim_speed_selected.connect(func(spd: float) -> void:
		audio_synth.play_ui_click()
		sim_speed = spd
	)
	hud.time_of_day_slider_changed.connect(func(h: float) -> void:
		lighting_rig.set_time_of_day(h)
	)
	hud.heatmap_selected.connect(func(mode: int) -> void:
		audio_synth.play_ui_click()
		coaster_system.set_heatmap_mode(mode)
	)
	hud.park_tool_selected.connect(func(tid: String) -> void:
		audio_synth.play_ui_click()
		if tid != ParkBuilder.TOOL_NONE and coaster_system.is_building:
			coaster_system.cancel_building()
		park_builder.set_tool(tid)
	)
	hud.start_new_coaster_pressed.connect(func() -> void:
		audio_synth.play_ui_click()
		park_builder.set_tool(ParkBuilder.TOOL_NONE)
		coaster_system.start_new_coaster_placement()
		hud.show_toast("Click on Solstice Ridge plateau to place your new Coaster Station")
	)
	hud.builder_param_changed.connect(func() -> void:
		audio_synth.play_ui_click()
		if coaster_system.builder_preset != CoasterSystem.PRESET_NONE:
			coaster_system.builder_preset = CoasterSystem.PRESET_NONE
			hud.on_builder_state_changed(coaster_system.is_building)
		coaster_system.update_segment_ghost()
	)
	hud.builder_preset_selected.connect(func(preset_id: String) -> void:
		audio_synth.play_ui_click()
		coaster_system.set_builder_preset(preset_id)
		if coaster_system.builder_preset != CoasterSystem.PRESET_NONE:
			var pname: String = coaster_system.get_preset_display_name(coaster_system.builder_preset)
			var pcost: int = int(coaster_system.get_preset_cost())
			hud.show_toast("Previewing %s ($%d) — click + PLACE or press SPACE to build" % [pname, pcost], 3.2)
	)
	hud.builder_place_pressed.connect(func() -> void:
		var seg_cost: float = coaster_system.get_preset_cost()
		var was_preset: String = coaster_system.builder_preset
		if coaster_system.place_next_segment():
			audio_synth.play_cash_chime() if was_preset != CoasterSystem.PRESET_NONE else audio_synth.play_ui_click()
			economy_manager.spend_cash(seg_cost)
			if was_preset != CoasterSystem.PRESET_NONE:
				hud.show_toast("Built %s (-$%d)" % [coaster_system.get_preset_display_name(was_preset), int(seg_cost)], 2.4)
	)
	hud.builder_undo_pressed.connect(func() -> void:
		if coaster_system.undo_last_segment():
			audio_synth.play_ui_click()
	)
	hud.builder_autocomplete_pressed.connect(func() -> void:
		if coaster_system.auto_complete_circuit():
			audio_synth.play_cash_chime()
			hud.show_toast("Coaster circuit completed & opened! Click RIDE POV to test!", 4.0)
	)
	hud.builder_cancel_pressed.connect(func() -> void:
		audio_synth.play_ui_click()
		coaster_system.cancel_building()
	)
	hud.coaster_state_pressed.connect(func(cid: int, st: int) -> void:
		audio_synth.play_ui_click()
		coaster_system.set_coaster_state(cid, st)
	)
	hud.coaster_price_changed.connect(func(cid: int, p: float) -> void:
		coaster_system.set_coaster_ticket_price(cid, p)
	)
	hud.coaster_trains_changed.connect(func(cid: int, cnt: int) -> void:
		audio_synth.play_ui_click()
		coaster_system.set_coaster_train_count(cid, cnt)
	)
	hud.ride_pov_pressed.connect(func(cid: int) -> void:
		audio_synth.play_ui_click()
		camera_controller.enter_pov_mode(cid)
	)
	hud.follow_cam_pressed.connect(func(cid: int) -> void:
		audio_synth.play_ui_click()
		camera_controller.enter_follow_mode(cid)
	)
	hud.exit_pov_pressed.connect(func() -> void:
		audio_synth.play_ui_click()
		camera_controller.enter_drone_mode()
	)
	hud.mute_toggled.connect(func() -> void:
		var is_m: bool = audio_synth.toggle_mute()
		hud.set_muted_label(is_m)
	)
	hud.coaster_cycle_pressed.connect(func(cid: int) -> void:
		audio_synth.play_ui_click()
		coaster_system.select_coaster(cid)
		var c: Dictionary = coaster_system.get_coaster(cid)
		if not c.is_empty():
			camera_controller.focus_on_point(c["station_pos"])
	)
	hud.save_park_pressed.connect(func() -> void:
		audio_synth.play_ui_click()
		save_park()
	)
	hud.load_park_pressed.connect(func() -> void:
		audio_synth.play_ui_click()
		load_park()
	)


# ==============================================================================
# PARK PERSISTENCE (PillowfortStorage + user:// JSON fallback)
# ==============================================================================

func _register_auto_save() -> void:
	_unsub_auto_save = PillowfortStorage.on_auto_save(func(_reason: String) -> Dictionary:
		if not _is_initialized:
			return {}
		return {SAVE_KEY: build_park_save_data()}
	, {"intervalMs": 20000})


func _finite_float(val: Variant, fallback: float) -> float:
	if val is int or val is float:
		var f: float = float(val)
		if not is_nan(f) and not is_inf(f):
			return f
	return fallback


func build_park_save_data() -> Dictionary:
	var completed_ms: Array = []
	for m in economy_manager.milestones:
		if bool(m.get("completed", false)):
			completed_ms.append(str(m.get("id", "")))
	return {
		"schemaVersion": 1,
		"park_cash": snappedf(economy_manager.park_cash, 0.01),
		"time_of_day": snappedf(lighting_rig.current_hour, 0.05),
		"completed_milestones": completed_ms,
		"coasters": coaster_system.serialize_coasters(),
		"park": park_builder.serialize_park(),
	}


func save_park() -> void:
	if not _is_initialized:
		return
	var payload: Dictionary = build_park_save_data()

	# Write JSON to user:// (works natively on desktop/headless)
	var local_ok: bool = false
	var f: FileAccess = FileAccess.open(LOCAL_SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload))
		f.close()
		local_ok = true

	# Also persist to PillowfortStorage so browser reloads & cloud sync retain the park
	var res: Dictionary = await PillowfortStorage.set_value(SAVE_KEY, payload)
	if not is_inside_tree():
		return
	if bool(res.get("ok", false)) or local_ok:
		audio_synth.play_cash_chime()
		hud.show_toast("Park saved! (%d coasters, %d rides, $%d)" % [
			coaster_system.coasters.size(),
			park_builder.attractions.size(),
			int(economy_manager.park_cash)
		], 3.2)
	else:
		hud.show_toast("Could not save park: %s" % str(res.get("error", "storage unavailable")), 3.2)


func load_park() -> void:
	if not _is_initialized:
		return
	var loaded: Variant = null

	# 1. Try PillowfortStorage first (persists across web reloads)
	var res: Dictionary = await PillowfortStorage.get_value(SAVE_KEY, null)
	if not is_inside_tree():
		return
	if bool(res.get("ok", false)) and res.get("data") is Dictionary:
		loaded = res["data"]

	# 2. Fallback to user:// JSON file (desktop / headless / local test)
	if loaded == null and FileAccess.file_exists(LOCAL_SAVE_PATH):
		var f: FileAccess = FileAccess.open(LOCAL_SAVE_PATH, FileAccess.READ)
		if f != null:
			var raw_text: String = f.get_as_text()
			f.close()
			var parsed: Variant = JSON.parse_string(raw_text)
			if parsed is Dictionary:
				loaded = parsed

	if not (loaded is Dictionary):
		hud.show_toast("No saved park found yet — click SAVE first!", 3.0)
		return

	apply_park_save_data(loaded as Dictionary)
	audio_synth.play_cash_chime()
	hud.show_toast("Park loaded! (%d coasters, %d rides, $%d)" % [
		coaster_system.coasters.size(),
		park_builder.attractions.size(),
		int(economy_manager.park_cash)
	], 3.4)


func apply_park_save_data(data: Dictionary) -> void:
	if camera_controller.mode != CameraController.MODE_DRONE:
		camera_controller.enter_drone_mode()

	economy_manager.park_cash = maxf(0.0, _finite_float(data.get("park_cash"), economy_manager.park_cash))
	var saved_hour: float = clampf(_finite_float(data.get("time_of_day"), lighting_rig.current_hour), 0.0, 23.9)
	lighting_rig.set_time_of_day(saved_hour)
	hud.sync_time_slider(saved_hour)

	var raw_ms: Variant = data.get("completed_milestones", [])
	if raw_ms is Array:
		var done_set: Array = raw_ms
		for m in economy_manager.milestones:
			var is_done: bool = done_set.has(str(m.get("id", "")))
			m["completed"] = is_done
			m["progress"] = 1.0 if is_done else 0.0

	var coasters_raw: Variant = data.get("coasters", null)
	if coasters_raw is Dictionary:
		coaster_system.load_serialized_coasters(coasters_raw as Dictionary)

	var park_raw: Variant = data.get("park", null)
	if park_raw is Dictionary:
		park_builder.load_serialized_park(park_raw as Dictionary)
		park_builder.set_night_factor(lighting_rig.get_night_factor())

	guest_manager.reset_guest_targets()
	hud.refresh_coaster_list()
	hud.update_hud_state(0.016, economy_manager, guest_manager, lighting_rig, coaster_system, camera_controller.mode)


func _unhandled_input(event: InputEvent) -> void:
	if not _is_initialized:
		return
	if camera_controller.mode != CameraController.MODE_DRONE:
		return

	# Hover ghost preview updates
	if event is InputEventMouseMotion:
		var mpos: Vector2 = (event as InputEventMouseMotion).position
		if coaster_system.is_building and coaster_system.placing_new_station:
			var hit: Dictionary = camera_controller.screen_to_terrain_point(mpos)
			if bool(hit.get("hit", false)):
				coaster_system.update_station_ghost(hit["pos"])
		elif park_builder.active_tool != ParkBuilder.TOOL_NONE:
			var hit: Dictionary = camera_controller.screen_to_terrain_point(mpos)
			if bool(hit.get("hit", false)):
				park_builder.update_ghost(hit["pos"])

	# Left click placement
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if coaster_system.is_building:
				if coaster_system.placing_new_station:
					var hit: Dictionary = camera_controller.screen_to_terrain_point(mb.position)
					if bool(hit.get("hit", false)):
						if coaster_system.place_station_at(hit["pos"]):
							economy_manager.spend_cash(1200.0)
							audio_synth.play_cash_chime()
							hud.show_toast("Station placed! Extrude track, pick Special Elements, or press SPACE.", 3.5)
						else:
							hud.show_toast("Place the station on the Solstice Ridge plateau!")
				else:
					var seg_cost: float = coaster_system.get_preset_cost()
					var was_preset: String = coaster_system.builder_preset
					if coaster_system.place_next_segment():
						economy_manager.spend_cash(seg_cost)
						audio_synth.play_cash_chime() if was_preset != CoasterSystem.PRESET_NONE else audio_synth.play_ui_click()
			elif park_builder.active_tool != ParkBuilder.TOOL_NONE:
				var hit: Dictionary = camera_controller.screen_to_terrain_point(mb.position)
				if bool(hit.get("hit", false)):
					var res: Dictionary = park_builder.try_place_at(hit["pos"], economy_manager.park_cash)
					if bool(res.get("ok", false)):
						economy_manager.spend_cash(float(res["cost"]))
						audio_synth.play_cash_chime()
						hud.show_toast("Built %s (-$%d)" % [str(res["name"]), int(res["cost"])], 2.2)
					elif res.has("reason"):
						hud.show_toast(str(res["reason"]), 2.5)

	# Space shortcut to extrude coaster segment or place active preset while building
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_SPACE:
		if coaster_system.is_building and not coaster_system.placing_new_station:
			var seg_cost: float = coaster_system.get_preset_cost()
			var was_preset: String = coaster_system.builder_preset
			if coaster_system.place_next_segment():
				economy_manager.spend_cash(seg_cost)
				audio_synth.play_cash_chime() if was_preset != CoasterSystem.PRESET_NONE else audio_synth.play_ui_click()


func _process(delta: float) -> void:
	if not _is_initialized:
		return
	var dt: float = minf(delta, 0.05)

	coaster_system.tick_simulation(dt, sim_speed)
	park_builder.tick_flat_rides(dt, sim_speed)
	var night_f: float = lighting_rig.get_night_factor()
	guest_manager.tick_guests(dt, sim_speed, economy_manager.park_rating, night_f)
	economy_manager.tick_economy(dt, sim_speed, coaster_system, park_builder, guest_manager, night_f)
	camera_controller.tick_camera(dt)

	# Update procedural coaster audio based on active POV or selected coaster
	var focus_cid: int = camera_controller.target_coaster_id if camera_controller.mode != CameraController.MODE_DRONE else coaster_system.selected_coaster_id
	var telem: Dictionary = coaster_system.get_lead_train_live_telemetry(focus_cid)
	if not telem.is_empty():
		audio_synth.update_coaster_audio(
			dt,
			camera_controller.mode == CameraController.MODE_POV,
			float(telem["speed_ms"]),
			int(telem["seg_type"]),
			bool(telem["is_moving"]) and sim_speed > 0.0
		)

	# Refresh HUD at ~15 Hz for crisp telemetry with minimal UI layout overhead
	_hud_accum += dt
	if _hud_accum >= 0.065:
		_hud_accum = 0.0
		hud.update_hud_state(0.065, economy_manager, guest_manager, lighting_rig, coaster_system, camera_controller.mode)
