class_name ParkHUD
extends CanvasLayer

## AAA Dark-Glass Architectural HUD for APEX KINETIC:
## - Top Bar: Park Name, Cash & Trend, Guest Count, Park Rating, Sim Speed, Time-of-Day slider, Milestones, Mute
## - Bottom Dock: Compact category tabs (Coaster Architect, Thrill Rides, Paths & Plazas, Pavilions, Scenery, Telemetry)
## - Collapsible Right Inspector: Coaster stats, G-Force Sparkline, Biometric bars, Ticket Price, Train Count, POV/Follow, Open/Test/Close
## - POV Telemetry HUD Overlay: minimalist speed/G/height readout during Front-Row POV rides
## - Bottom-Left Live Park Feed & Milestones Modal

signal sim_speed_selected(speed: float)
signal time_of_day_slider_changed(hour: float)
signal heatmap_selected(mode: int)
signal park_tool_selected(tool_id: String)
signal start_new_coaster_pressed()
signal builder_param_changed()
signal builder_preset_selected(preset_id: String)
signal builder_place_pressed()
signal builder_undo_pressed()
signal builder_autocomplete_pressed()
signal builder_cancel_pressed()
signal coaster_state_pressed(cid: int, state: int)
signal coaster_price_changed(cid: int, price: float)
signal coaster_trains_changed(cid: int, count: int)
signal ride_pov_pressed(cid: int)
signal follow_cam_pressed(cid: int)
signal exit_pov_pressed()
signal mute_toggled()
signal coaster_cycle_pressed(cid: int)
signal save_park_pressed()
signal load_park_pressed()

var _font_bold: FontVariation
var _font_reg: FontVariation
var _theme: Theme

var _root_margin: MarginContainer
var _top_bar: PanelContainer
var _cash_lbl: Label
var _trend_lbl: Label
var _guests_lbl: Label
var _rush_badge: Label
var _rating_lbl: Label
var _time_lbl: Label
var _time_slider: HSlider
var _speed_btns: Dictionary = {}
var _mute_btn: Button

var _bottom_area: VBoxContainer
var _tool_tray: PanelContainer
var _tool_tray_vbox: VBoxContainer
var _tool_tray_box: HBoxContainer
var _dock_tabs: Dictionary = {}
var _active_tab: String = ""

var _inspector_wrap: VBoxContainer
var _inspector_panel: PanelContainer
var _inspector_toggle_btn: Button
var _inspector_visible: bool = true
var _insp_coaster_select: OptionButton
var _insp_status_lbl: Label
var _insp_speed_lbl: Label
var _insp_drop_lbl: Label
var _insp_g_lbl: Label
var _insp_safety_lbl: Label
var _insp_sparkline: GForceSparkline
var _insp_bio_bars: Dictionary = {}
var _insp_price_slider: HSlider
var _insp_price_lbl: Label
var _insp_state_btns: Dictionary = {}
var _insp_train_btns: Dictionary = {}

var _feed_panel: PanelContainer
var _feed_toggle: Button
var _feed_hidden := false
var _feed_vbox: VBoxContainer
var _feed_lines: Array[String] = []

var _pov_overlay: PanelContainer
var _pov_speed_lbl: Label
var _pov_vg_lbl: Label
var _pov_lg_lbl: Label
var _pov_height_lbl: Label

var _milestones_modal: PanelContainer
var _milestones_vbox: VBoxContainer
var _toast_lbl: Label
var _toast_timer: float = 0.0

var _loading_overlay: ColorRect
var _loading_status_lbl: Label
var _loading_bar: ProgressBar

var _coaster_system: CoasterSystem
var _suppress_signals: bool = false


func _ready() -> void:
	layer = 10
	_build_typography_and_theme()
	_build_ui_tree()


func setup(coaster_system: CoasterSystem) -> void:
	_coaster_system = coaster_system
	refresh_coaster_list()


func _make_font(ttf_path: String) -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = load(ttf_path)
	fv.fallbacks = [
		load("res://assets/fonts/NotoSansSymbols2-Regular.ttf"),
		load("res://assets/fonts/NotoEmoji-Regular.ttf"),
	]
	return fv


func _make_glass_style(bg: Color, border: Color, radius: int = 6, pad_h: int = 12, pad_v: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	sb.shadow_size = 6
	return sb


func _build_typography_and_theme() -> void:
	_font_bold = _make_font("res://assets/fonts/ChakraPetch-Bold.ttf")
	_font_reg = _make_font("res://assets/fonts/ChakraPetch-Regular.ttf")

	var is_touch: bool = DisplayServer.is_touchscreen_available()
	var base_sz: int = 18 if is_touch else 14

	_theme = Theme.new()
	_theme.default_font = _font_reg
	_theme.default_font_size = base_sz

	var glass_panel := _make_glass_style(Color(0.055, 0.078, 0.118, 0.86), Color(0.24, 0.68, 0.86, 0.42), 7, 12, 8)
	_theme.set_stylebox("panel", "PanelContainer", glass_panel)

	var btn_norm := _make_glass_style(Color(0.09, 0.13, 0.20, 0.88), Color(0.30, 0.52, 0.68, 0.45), 5, 11, 6)
	var btn_hov := _make_glass_style(Color(0.14, 0.22, 0.32, 0.94), Color(0.22, 0.84, 0.98, 0.82), 5, 11, 6)
	var btn_prs := _make_glass_style(Color(0.12, 0.46, 0.62, 0.95), Color(0.30, 0.92, 1.0, 1.0), 5, 11, 6)
	_theme.set_stylebox("normal", "Button", btn_norm)
	_theme.set_stylebox("hover", "Button", btn_hov)
	_theme.set_stylebox("pressed", "Button", btn_prs)
	_theme.set_stylebox("focus", "Button", btn_hov)
	_theme.set_font("font", "Button", _font_bold)
	_theme.set_font_size("font_size", "Button", 15 if is_touch else 13)
	_theme.set_color("font_color", "Button", Color(0.92, 0.96, 1.0))
	_theme.set_color("font_hover_color", "Button", Color(1.0, 1.0, 1.0))
	_theme.set_color("font_pressed_color", "Button", Color(1.0, 1.0, 1.0))

	_theme.set_color("font_color", "Label", Color(0.90, 0.94, 0.98))

	var pb_bg := _make_glass_style(Color(0.04, 0.06, 0.09, 0.9), Color(0.22, 0.34, 0.45, 0.4), 3, 0, 0)
	var pb_fill := _make_glass_style(Color(0.16, 0.78, 0.94, 0.92), Color(0.4, 0.92, 1.0, 0.8), 3, 0, 0)
	_theme.set_stylebox("background", "ProgressBar", pb_bg)
	_theme.set_stylebox("fill", "ProgressBar", pb_fill)


func _build_ui_tree() -> void:
	_root_margin = MarginContainer.new()
	_root_margin.name = "HUDRoot"
	_root_margin.theme = _theme
	_root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_margin.add_theme_constant_override("margin_left", 14)
	_root_margin.add_theme_constant_override("margin_right", 14)
	_root_margin.add_theme_constant_override("margin_top", 12)
	_root_margin.add_theme_constant_override("margin_bottom", 12)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_margin)

	var main_overlay := Control.new()
	main_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_margin.add_child(main_overlay)

	_build_top_bar(main_overlay)
	_build_inspector(main_overlay)
	_build_bottom_dock(main_overlay)
	_build_park_feed(main_overlay)
	_build_pov_overlay(main_overlay)
	_build_milestones_modal(main_overlay)

	# Floating centered toast notification
	_toast_lbl = Label.new()
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_override("font", _font_bold)
	_toast_lbl.add_theme_font_size_override("font_size", 16)
	_toast_lbl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.36))
	_toast_lbl.add_theme_constant_override("outline_size", 4)
	_toast_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_toast_lbl.anchor_left = 0.25
	_toast_lbl.anchor_right = 0.75
	_toast_lbl.anchor_top = 0.09
	_toast_lbl.anchor_bottom = 0.14
	_toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_lbl.visible = false
	main_overlay.add_child(_toast_lbl)

	_build_loading_overlay()


func _build_loading_overlay() -> void:
	_loading_overlay = ColorRect.new()
	_loading_overlay.name = "StartupLoadingOverlay"
	_loading_overlay.color = Color(0.035, 0.052, 0.082, 1.0)
	_loading_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_loading_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.theme = _theme
	_loading_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(380, 0)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var title := Label.new()
	title.text = "APEX KINETIC"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", _font_bold)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.24, 0.88, 1.0))
	vb.add_child(title)

	var sub := Label.new()
	sub.text = "SOLSTICE RIDGE  •  COASTER ENGINEERING SIM"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", Color(0.72, 0.82, 0.90))
	vb.add_child(sub)

	_loading_bar = ProgressBar.new()
	_loading_bar.max_value = 100.0
	_loading_bar.value = 5.0
	_loading_bar.show_percentage = false
	_loading_bar.custom_minimum_size = Vector2(340, 10)
	vb.add_child(_loading_bar)

	_loading_status_lbl = Label.new()
	_loading_status_lbl.text = "Initializing Solstice Ridge..."
	_loading_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_status_lbl.add_theme_font_size_override("font_size", 12)
	_loading_status_lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.96))
	vb.add_child(_loading_status_lbl)


func set_loading_progress(progress: float, status: String) -> void:
	if _loading_bar != null:
		_loading_bar.value = clampf(progress, 0.0, 1.0) * 100.0
	if _loading_status_lbl != null:
		_loading_status_lbl.text = status


func fade_out_loading_overlay() -> void:
	if _loading_overlay == null or not is_inside_tree():
		return
	_loading_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(_loading_overlay, "modulate:a", 0.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_loading_overlay):
			_loading_overlay.visible = false
	)


func _build_top_bar(parent: Control) -> void:
	_top_bar = PanelContainer.new()
	_top_bar.anchor_left = 0.0
	_top_bar.anchor_right = 1.0
	_top_bar.anchor_top = 0.0
	_top_bar.anchor_bottom = 0.0
	_top_bar.offset_bottom = 52
	parent.add_child(_top_bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	_top_bar.add_child(hbox)

	# Brand title
	var brand_box := VBoxContainer.new()
	brand_box.add_theme_constant_override("separation", 0)
	var title := Label.new()
	title.text = "APEX KINETIC"
	title.add_theme_font_override("font", _font_bold)
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(0.24, 0.88, 1.0))
	brand_box.add_child(title)
	var sub := Label.new()
	sub.text = "SOLSTICE RIDGE"
	sub.add_theme_font_size_override("font_size", 10)
	sub.add_theme_color_override("font_color", Color(0.72, 0.80, 0.88))
	brand_box.add_child(sub)
	hbox.add_child(brand_box)

	hbox.add_child(VSeparator.new())

	# Cash & Hourly Trend
	var cash_box := VBoxContainer.new()
	cash_box.add_theme_constant_override("separation", 0)
	_cash_lbl = Label.new()
	_cash_lbl.text = "$45,000"
	_cash_lbl.add_theme_font_override("font", _font_bold)
	_cash_lbl.add_theme_font_size_override("font_size", 16)
	_cash_lbl.add_theme_color_override("font_color", Color(0.32, 0.94, 0.62))
	cash_box.add_child(_cash_lbl)
	_trend_lbl = Label.new()
	_trend_lbl.text = "+$420 / hr"
	_trend_lbl.add_theme_font_size_override("font_size", 11)
	_trend_lbl.add_theme_color_override("font_color", Color(0.68, 0.82, 0.76))
	cash_box.add_child(_trend_lbl)
	hbox.add_child(cash_box)

	# Guests + live Thrill Seekers Rush indicator badge
	_guests_lbl = Label.new()
	_guests_lbl.text = "44 GUESTS"
	_guests_lbl.add_theme_font_override("font", _font_bold)
	_guests_lbl.add_theme_font_size_override("font_size", 14)
	hbox.add_child(_guests_lbl)

	_rush_badge = Label.new()
	_rush_badge.text = "⚡ RUSH"
	_rush_badge.add_theme_font_override("font", _font_bold)
	_rush_badge.add_theme_font_size_override("font_size", 12)
	_rush_badge.add_theme_color_override("font_color", Color(1.0, 0.76, 0.24))
	_rush_badge.visible = false
	hbox.add_child(_rush_badge)

	# Park Rating
	_rating_lbl = Label.new()
	_rating_lbl.text = "★ 3.9"
	_rating_lbl.add_theme_font_override("font", _font_bold)
	_rating_lbl.add_theme_font_size_override("font_size", 15)
	_rating_lbl.add_theme_color_override("font_color", Color(0.98, 0.80, 0.28))
	hbox.add_child(_rating_lbl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(spacer)

	# Live Time-of-Day lighting slider
	var tod_box := VBoxContainer.new()
	tod_box.add_theme_constant_override("separation", 2)
	_time_lbl = Label.new()
	_time_lbl.text = "17:12  GOLDEN HOUR"
	_time_lbl.add_theme_font_override("font", _font_bold)
	_time_lbl.add_theme_font_size_override("font_size", 11)
	_time_lbl.add_theme_color_override("font_color", Color(0.98, 0.78, 0.44))
	_time_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tod_box.add_child(_time_lbl)

	_time_slider = HSlider.new()
	_time_slider.min_value = 6.0
	_time_slider.max_value = 23.5
	_time_slider.step = 0.1
	_time_slider.value = 17.2
	_time_slider.custom_minimum_size = Vector2(114, 16)
	_time_slider.focus_mode = Control.FOCUS_NONE
	_time_slider.value_changed.connect(func(v: float) -> void:
		if not _suppress_signals:
			time_of_day_slider_changed.emit(v)
	)
	tod_box.add_child(_time_slider)
	hbox.add_child(tod_box)

	# Sim Speed controls (Pause / 1x / 3x)
	var spd_box := HBoxContainer.new()
	spd_box.add_theme_constant_override("separation", 3)
	for entry in [["❚❚", 0.0], ["1x", 1.0], ["3x", 3.0]]:
		var b := _make_btn(str(entry[0]))
		var spd: float = float(entry[1])
		b.pressed.connect(func() -> void:
			_highlight_speed(spd)
			sim_speed_selected.emit(spd)
		)
		spd_box.add_child(b)
		_speed_btns[spd] = b
	hbox.add_child(spd_box)
	_highlight_speed(1.0)

	# Save / Load Park buttons
	var save_btn := _make_btn("SAVE")
	save_btn.add_theme_color_override("font_color", Color(0.32, 0.96, 0.68))
	save_btn.pressed.connect(func() -> void:
		save_park_pressed.emit()
	)
	hbox.add_child(save_btn)

	var load_btn := _make_btn("LOAD")
	load_btn.add_theme_color_override("font_color", Color(0.36, 0.88, 1.0))
	load_btn.pressed.connect(func() -> void:
		load_park_pressed.emit()
	)
	hbox.add_child(load_btn)

	# Milestones & Audio buttons
	var ms_btn := _make_btn("GOALS")
	ms_btn.pressed.connect(func() -> void:
		_milestones_modal.visible = not _milestones_modal.visible
	)
	hbox.add_child(ms_btn)

	_mute_btn = _make_btn("SFX")
	_mute_btn.pressed.connect(func() -> void:
		mute_toggled.emit()
	)
	hbox.add_child(_mute_btn)


func _build_inspector(parent: Control) -> void:
	_inspector_wrap = VBoxContainer.new()
	_inspector_wrap.anchor_left = 1.0
	_inspector_wrap.anchor_right = 1.0
	_inspector_wrap.anchor_top = 0.0
	_inspector_wrap.anchor_bottom = 0.0
	_inspector_wrap.offset_left = -278
	_inspector_wrap.offset_right = 0
	_inspector_wrap.offset_top = 72
	_inspector_wrap.offset_bottom = 536
	_inspector_wrap.add_theme_constant_override("separation", 4)
	_inspector_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_inspector_wrap)

	var hdr_row := HBoxContainer.new()
	hdr_row.alignment = BoxContainer.ALIGNMENT_END
	hdr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspector_toggle_btn = _make_btn("INSPECTOR ▾")
	_inspector_toggle_btn.pressed.connect(func() -> void:
		_inspector_visible = not _inspector_visible
		_inspector_panel.visible = _inspector_visible
		_inspector_toggle_btn.text = "INSPECTOR ▾" if _inspector_visible else "INSPECTOR ▸"
	)
	hdr_row.add_child(_inspector_toggle_btn)
	_inspector_wrap.add_child(hdr_row)

	_inspector_panel = PanelContainer.new()
	_inspector_panel.custom_minimum_size = Vector2(272, 0)
	_inspector_wrap.add_child(_inspector_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	_inspector_panel.add_child(vbox)

	# Coaster selector dropdown
	_insp_coaster_select = OptionButton.new()
	_insp_coaster_select.focus_mode = Control.FOCUS_NONE
	_insp_coaster_select.item_selected.connect(func(idx: int) -> void:
		if not _suppress_signals:
			var cid: int = _insp_coaster_select.get_item_id(idx)
			coaster_cycle_pressed.emit(cid)
	)
	vbox.add_child(_insp_coaster_select)

	# Camera actions: Front-Row POV & Follow Train
	var cam_row := HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 6)
	var pov_btn := _make_btn("RIDE POV")
	pov_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pov_btn.add_theme_color_override("font_color", Color(0.24, 0.94, 1.0))
	pov_btn.pressed.connect(func() -> void:
		if _coaster_system != null:
			ride_pov_pressed.emit(_coaster_system.selected_coaster_id)
	)
	var fol_btn := _make_btn("FOLLOW")
	fol_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fol_btn.pressed.connect(func() -> void:
		if _coaster_system != null:
			follow_cam_pressed.emit(_coaster_system.selected_coaster_id)
	)
	cam_row.add_child(pov_btn)
	cam_row.add_child(fol_btn)
	vbox.add_child(cam_row)

	# Ride Status: OPEN / TEST / CLOSE
	var state_row := HBoxContainer.new()
	state_row.add_theme_constant_override("separation", 4)
	for entry in [["OPEN", CoasterSystem.STATE_OPEN], ["TEST", CoasterSystem.STATE_TESTING], ["CLOSE", CoasterSystem.STATE_CLOSED]]:
		var b := _make_btn(str(entry[0]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st_id: int = int(entry[1])
		b.pressed.connect(func() -> void:
			if _coaster_system != null:
				coaster_state_pressed.emit(_coaster_system.selected_coaster_id, st_id)
		)
		state_row.add_child(b)
		_insp_state_btns[st_id] = b
	vbox.add_child(state_row)

	# Telemetry Readouts
	_insp_status_lbl = Label.new()
	_insp_status_lbl.add_theme_font_size_override("font_size", 12)
	_insp_status_lbl.add_theme_color_override("font_color", Color(0.68, 0.80, 0.90))
	vbox.add_child(_insp_status_lbl)

	_insp_speed_lbl = Label.new()
	_insp_speed_lbl.add_theme_font_override("font", _font_bold)
	_insp_speed_lbl.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_insp_speed_lbl)

	_insp_drop_lbl = Label.new()
	_insp_drop_lbl.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_insp_drop_lbl)

	_insp_g_lbl = Label.new()
	_insp_g_lbl.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_insp_g_lbl)

	_insp_safety_lbl = Label.new()
	_insp_safety_lbl.add_theme_font_override("font", _font_bold)
	_insp_safety_lbl.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_insp_safety_lbl)

	# Real-time G-Force Sparkline
	var sp_title := Label.new()
	sp_title.text = "LIVE G-FORCE TELEMETRY (VERT / LAT)"
	sp_title.add_theme_font_size_override("font_size", 10)
	sp_title.add_theme_color_override("font_color", Color(0.60, 0.74, 0.86))
	vbox.add_child(sp_title)

	_insp_sparkline = GForceSparkline.new()
	vbox.add_child(_insp_sparkline)

	# Guest Biometric Model bars
	var bio_hdr := Label.new()
	bio_hdr.text = "GUEST BIOMETRIC MODEL"
	bio_hdr.add_theme_font_size_override("font_size", 10)
	bio_hdr.add_theme_color_override("font_color", Color(0.60, 0.74, 0.86))
	vbox.add_child(bio_hdr)

	for bkey in ["adrenaline", "flow", "comfort", "motion_strain"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var lbl := Label.new()
		lbl.text = bkey.replace("_", " ").to_upper()
		lbl.custom_minimum_size = Vector2(98, 0)
		lbl.add_theme_font_size_override("font_size", 11)
		row.add_child(lbl)
		var bar := ProgressBar.new()
		bar.max_value = 100.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(110, 11)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		vbox.add_child(row)
		_insp_bio_bars[bkey] = bar

	# Ticket Price Slider & Train Count
	var price_row := HBoxContainer.new()
	_insp_price_lbl = Label.new()
	_insp_price_lbl.text = "TICKET: $18"
	_insp_price_lbl.add_theme_font_size_override("font_size", 12)
	_insp_price_lbl.custom_minimum_size = Vector2(92, 0)
	price_row.add_child(_insp_price_lbl)
	_insp_price_slider = HSlider.new()
	_insp_price_slider.min_value = 4.0
	_insp_price_slider.max_value = 35.0
	_insp_price_slider.step = 1.0
	_insp_price_slider.value = 18.0
	_insp_price_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_insp_price_slider.focus_mode = Control.FOCUS_NONE
	_insp_price_slider.value_changed.connect(func(v: float) -> void:
		_insp_price_lbl.text = "TICKET: $%d" % int(v)
		if not _suppress_signals and _coaster_system != null:
			coaster_price_changed.emit(_coaster_system.selected_coaster_id, v)
	)
	price_row.add_child(_insp_price_slider)
	vbox.add_child(price_row)

	var train_row := HBoxContainer.new()
	train_row.add_theme_constant_override("separation", 6)
	var tlbl := Label.new()
	tlbl.text = "TRAINS:"
	tlbl.add_theme_font_size_override("font_size", 12)
	train_row.add_child(tlbl)
	for tc in [1, 2]:
		var tb := _make_btn("%d TRAIN" % tc if tc == 1 else "%d TRAINS" % tc)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cnt: int = tc
		tb.pressed.connect(func() -> void:
			if _coaster_system != null:
				coaster_trains_changed.emit(_coaster_system.selected_coaster_id, cnt)
		)
		train_row.add_child(tb)
		_insp_train_btns[tc] = tb
	vbox.add_child(train_row)


func _build_bottom_dock(parent: Control) -> void:
	_bottom_area = VBoxContainer.new()
	_bottom_area.anchor_left = 0.0
	_bottom_area.anchor_right = 1.0
	_bottom_area.anchor_top = 1.0
	_bottom_area.anchor_bottom = 1.0
	_bottom_area.offset_top = -172
	_bottom_area.offset_bottom = 0
	_bottom_area.alignment = BoxContainer.ALIGNMENT_END
	_bottom_area.add_theme_constant_override("separation", 6)
	_bottom_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_bottom_area)

	# Dynamic Tool Tray above dock tabs
	var tray_center := HBoxContainer.new()
	tray_center.alignment = BoxContainer.ALIGNMENT_CENTER
	tray_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_area.add_child(tray_center)

	_tool_tray = PanelContainer.new()
	_tool_tray.visible = false
	tray_center.add_child(_tool_tray)

	_tool_tray_vbox = VBoxContainer.new()
	_tool_tray_vbox.add_theme_constant_override("separation", 6)
	_tool_tray.add_child(_tool_tray_vbox)

	_tool_tray_box = HBoxContainer.new()
	_tool_tray_box.add_theme_constant_override("separation", 8)
	_tool_tray_vbox.add_child(_tool_tray_box)

	# Compact Bottom Dock Tabs
	var dock_center := HBoxContainer.new()
	dock_center.alignment = BoxContainer.ALIGNMENT_CENTER
	dock_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_area.add_child(dock_center)

	var dock_panel := PanelContainer.new()
	dock_center.add_child(dock_panel)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	dock_panel.add_child(tab_row)

	var tabs: Array = [
		["coaster", "COASTER ARCHITECT"],
		["rides", "THRILL RIDES"],
		["paths", "PATHS & PLAZAS"],
		["pavilions", "PAVILIONS"],
		["scenery", "SCENERY"],
		["telemetry", "TELEMETRY HEATMAP"],
	]
	for t in tabs:
		var tid: String = str(t[0])
		var b := _make_btn(str(t[1]))
		b.pressed.connect(func() -> void:
			_toggle_dock_tab(tid)
		)
		tab_row.add_child(b)
		_dock_tabs[tid] = b


func _toggle_dock_tab(tid: String) -> void:
	if _active_tab == tid:
		_active_tab = ""
		_tool_tray.visible = false
		park_tool_selected.emit(ParkBuilder.TOOL_NONE)
		_update_tab_highlights()
		return
	_active_tab = tid
	_rebuild_tool_tray()
	_update_tab_highlights()


func _update_tab_highlights() -> void:
	for k in _dock_tabs.keys():
		var b: Button = _dock_tabs[k]
		b.modulate = Color(0.55, 0.96, 1.0) if k == _active_tab else Color(1.0, 1.0, 1.0)


func _rebuild_tool_tray() -> void:
	for c in _tool_tray_vbox.get_children():
		if c != _tool_tray_box:
			c.queue_free()
	for c in _tool_tray_box.get_children():
		c.queue_free()
	_tool_tray.visible = (_active_tab != "")
	if _active_tab == "":
		return

	if _active_tab == "coaster":
		if _coaster_system != null and _coaster_system.is_building:
			_populate_coaster_builder_controls()
		else:
			var start_b := _make_btn("+ NEW CUSTOM COASTER")
			start_b.add_theme_color_override("font_color", Color(0.28, 0.96, 1.0))
			start_b.pressed.connect(func() -> void:
				start_new_coaster_pressed.emit()
			)
			_tool_tray_box.add_child(start_b)

			var hint := Label.new()
			hint.text = "Click Solstice Ridge plateau to place station, then extrude track or add Loops, Corkscrews, Zero-G Rolls & Helices!"
			hint.add_theme_font_size_override("font_size", 12)
			hint.add_theme_color_override("font_color", Color(0.75, 0.85, 0.94))
			_tool_tray_box.add_child(hint)
	elif _active_tab == "rides":
		_add_tool_btn("GYRO PENDULUM ($6,500)", ParkBuilder.TOOL_GYRO_PENDULUM)
		_add_tool_btn("APEX DROP TOWER ($8,200)", ParkBuilder.TOOL_DROP_TOWER)
	elif _active_tab == "paths":
		_add_tool_btn("COBBLESTONE WALK ($45)", ParkBuilder.TOOL_PATH_COBBLE)
		_add_tool_btn("MODERN PLAZA ($65)", ParkBuilder.TOOL_PATH_PLAZA)
	elif _active_tab == "pavilions":
		_add_tool_btn("BISTRO TERRACE ($2,800)", ParkBuilder.TOOL_BISTRO)
		_add_tool_btn("KINETIC MERCH ($2,400)", ParkBuilder.TOOL_MERCH)
	elif _active_tab == "scenery":
		_add_tool_btn("PINE GROVE ($350)", ParkBuilder.TOOL_PINE_GROVE)
		_add_tool_btn("PLAZA LANTERN ($180)", ParkBuilder.TOOL_LANTERN)
		_add_tool_btn("KINETIC SCULPTURE ($950)", ParkBuilder.TOOL_SCULPTURE)
	elif _active_tab == "telemetry":
		for hm in [
			["OFF", TrackMeshBuilder.HEATMAP_NONE],
			["SPEED", TrackMeshBuilder.HEATMAP_SPEED],
			["VERTICAL G", TrackMeshBuilder.HEATMAP_VERTICAL_G],
			["LATERAL G", TrackMeshBuilder.HEATMAP_LATERAL_G],
			["AIRTIME", TrackMeshBuilder.HEATMAP_AIRTIME],
		]:
			var b := _make_btn(str(hm[0]))
			var mode_id: int = int(hm[1])
			b.pressed.connect(func() -> void:
				heatmap_selected.emit(mode_id)
			)
			_tool_tray_box.add_child(b)


func _populate_coaster_builder_controls() -> void:
	if _coaster_system.placing_new_station:
		var lbl := Label.new()
		lbl.text = "CLICK ON SOLSTICE RIDGE PLATEAU TO PLACE COASTER STATION"
		lbl.add_theme_font_override("font", _font_bold)
		lbl.add_theme_color_override("font_color", Color(0.28, 0.96, 1.0))
		_tool_tray_box.add_child(lbl)
		var cancel_b := _make_btn("CANCEL")
		cancel_b.pressed.connect(func() -> void: builder_cancel_pressed.emit())
		_tool_tray_box.add_child(cancel_b)
		return

	# Row 1: Segment Type, Pitch/Turn/Len Steppers, Auto-Bank, Place, Undo, Auto-Complete, Exit
	var seg_opt := OptionButton.new()
	seg_opt.focus_mode = Control.FOCUS_NONE
	seg_opt.add_item("Standard", TrackMeshBuilder.SEG_STANDARD)
	seg_opt.add_item("Chain Lift", TrackMeshBuilder.SEG_CHAIN_LIFT)
	seg_opt.add_item("LSM Launch", TrackMeshBuilder.SEG_LSM_LAUNCH)
	seg_opt.add_item("Brake Run", TrackMeshBuilder.SEG_BRAKE_RUN)
	for i in range(seg_opt.item_count):
		if seg_opt.get_item_id(i) == _coaster_system.builder_seg_type:
			seg_opt.select(i)
	seg_opt.item_selected.connect(func(idx: int) -> void:
		_coaster_system.builder_seg_type = seg_opt.get_item_id(idx)
		builder_param_changed.emit()
	)
	_tool_tray_box.add_child(seg_opt)

	# Pitch / Turn / Len compact steppers
	_add_builder_stepper("PITCH", -55.0, 55.0, 10.0, func() -> float: return _coaster_system.builder_pitch_deg, func(v: float) -> void: _coaster_system.builder_pitch_deg = v)
	_add_builder_stepper("TURN", -45.0, 45.0, 15.0, func() -> float: return _coaster_system.builder_turn_deg, func(v: float) -> void: _coaster_system.builder_turn_deg = v)
	_add_builder_stepper("LEN", 8.0, 26.0, 4.0, func() -> float: return _coaster_system.builder_length, func(v: float) -> void: _coaster_system.builder_length = v)

	var autobank_b := _make_btn("AUTO-BANK: ON" if _coaster_system.builder_auto_bank else "AUTO-BANK: OFF")
	autobank_b.pressed.connect(func() -> void:
		_coaster_system.builder_auto_bank = not _coaster_system.builder_auto_bank
		autobank_b.text = "AUTO-BANK: ON" if _coaster_system.builder_auto_bank else "AUTO-BANK: OFF"
		builder_param_changed.emit()
	)
	_tool_tray_box.add_child(autobank_b)

	var has_preset: bool = (_coaster_system.builder_preset != CoasterSystem.PRESET_NONE)
	var place_b := _make_btn("+ PLACE ELEMENT" if has_preset else "+ PLACE")
	place_b.add_theme_color_override("font_color", Color(0.32, 0.98, 0.62))
	place_b.pressed.connect(func() -> void: builder_place_pressed.emit())
	_tool_tray_box.add_child(place_b)

	var undo_b := _make_btn("UNDO")
	undo_b.pressed.connect(func() -> void: builder_undo_pressed.emit())
	_tool_tray_box.add_child(undo_b)

	var close_b := _make_btn("AUTO-COMPLETE")
	close_b.add_theme_color_override("font_color", Color(0.98, 0.84, 0.30))
	close_b.pressed.connect(func() -> void: builder_autocomplete_pressed.emit())
	_tool_tray_box.add_child(close_b)

	var cancel_b := _make_btn("EXIT")
	cancel_b.pressed.connect(func() -> void: builder_cancel_pressed.emit())
	_tool_tray_box.add_child(cancel_b)

	# Row 2: Preset Special Track Elements (smooth auto-banked math curves)
	var preset_row := HBoxContainer.new()
	preset_row.alignment = BoxContainer.ALIGNMENT_CENTER
	preset_row.add_theme_constant_override("separation", 8)
	_tool_tray_vbox.add_child(preset_row)

	var p_hdr := Label.new()
	p_hdr.text = "SPECIAL ELEMENTS:"
	p_hdr.add_theme_font_override("font", _font_bold)
	p_hdr.add_theme_font_size_override("font_size", 11)
	p_hdr.add_theme_color_override("font_color", Color(0.62, 0.82, 0.94))
	preset_row.add_child(p_hdr)

	var presets: Array = [
		["VERTICAL LOOP", CoasterSystem.PRESET_VERTICAL_LOOP],
		["CORKSCREW", CoasterSystem.PRESET_CORKSCREW],
		["ZERO-G ROLL", CoasterSystem.PRESET_ZERO_G_ROLL],
		["BANKED HELIX", CoasterSystem.PRESET_BANKED_HELIX],
	]
	for p in presets:
		var plabel: String = str(p[0])
		var pid: String = str(p[1])
		var pb := _make_btn(plabel)
		if _coaster_system.builder_preset == pid:
			pb.modulate = Color(0.45, 0.96, 1.0)
			pb.add_theme_color_override("font_color", Color(0.32, 0.98, 1.0))
		pb.pressed.connect(func() -> void:
			builder_preset_selected.emit(pid)
		)
		preset_row.add_child(pb)


func _add_builder_stepper(title: String, min_v: float, max_v: float, step_v: float, getter: Callable, setter: Callable) -> void:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var minus := _make_btn("-")
	var lbl := Label.new()
	lbl.text = "%s %d" % [title, int(getter.call())]
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.custom_minimum_size = Vector2(58, 0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var plus := _make_btn("+")
	minus.pressed.connect(func() -> void:
		var nv: float = clampf(float(getter.call()) - step_v, min_v, max_v)
		setter.call(nv)
		lbl.text = "%s %d" % [title, int(nv)]
		builder_param_changed.emit()
	)
	plus.pressed.connect(func() -> void:
		var nv: float = clampf(float(getter.call()) + step_v, min_v, max_v)
		setter.call(nv)
		lbl.text = "%s %d" % [title, int(nv)]
		builder_param_changed.emit()
	)
	box.add_child(minus)
	box.add_child(lbl)
	box.add_child(plus)
	_tool_tray_box.add_child(box)


func _add_tool_btn(label: String, tool_id: String) -> void:
	var b := _make_btn(label)
	b.pressed.connect(func() -> void:
		park_tool_selected.emit(tool_id)
		show_toast("Click on Solstice Ridge plateau to place: " + label)
	)
	_tool_tray_box.add_child(b)


func _build_park_feed(parent: Control) -> void:
	_feed_panel = PanelContainer.new()
	_feed_panel.anchor_left = 0.0
	_feed_panel.anchor_right = 0.0
	_feed_panel.anchor_top = 1.0
	_feed_panel.anchor_bottom = 1.0
	_feed_panel.offset_left = 0
	_feed_panel.offset_right = 278
	_feed_panel.offset_top = -274
	_feed_panel.offset_bottom = -176
	_feed_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_feed_panel)

	_feed_vbox = VBoxContainer.new()
	_feed_vbox.add_theme_constant_override("separation", 3)
	_feed_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed_panel.add_child(_feed_vbox)

	var hdr := Label.new()
	hdr.text = "LIVE GUEST BIOMETRIC FEED"
	hdr.add_theme_font_override("font", _font_bold)
	hdr.add_theme_font_size_override("font_size", 10)
	hdr.add_theme_color_override("font_color", Color(0.26, 0.86, 0.98))
	_feed_vbox.add_child(hdr)
	var feed_toggle := _make_btn("HIDE FEED")
	_feed_toggle = feed_toggle
	feed_toggle.anchor_top = 1.0
	feed_toggle.anchor_bottom = 1.0
	feed_toggle.offset_right = 140
	feed_toggle.offset_top = -60
	feed_toggle.offset_bottom = -30
	parent.add_child(feed_toggle)
	feed_toggle.pressed.connect(func() -> void:
		_feed_hidden = not _feed_hidden
		_feed_panel.visible = not _feed_hidden
		feed_toggle.text = "HIDE FEED" if _feed_panel.visible else "SHOW FEED"
	)


func _build_pov_overlay(parent: Control) -> void:
	_pov_overlay = PanelContainer.new()
	_pov_overlay.anchor_left = 0.5
	_pov_overlay.anchor_right = 0.5
	_pov_overlay.anchor_top = 1.0
	_pov_overlay.anchor_bottom = 1.0
	_pov_overlay.offset_left = -290
	_pov_overlay.offset_right = 290
	_pov_overlay.offset_top = -78
	_pov_overlay.offset_bottom = -8
	_pov_overlay.visible = false
	parent.add_child(_pov_overlay)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 18)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_pov_overlay.add_child(hbox)

	_pov_speed_lbl = _make_pov_stat(hbox, "SPEED", "0 km/h")
	_pov_vg_lbl = _make_pov_stat(hbox, "VERT G", "1.0 G")
	_pov_lg_lbl = _make_pov_stat(hbox, "LAT G", "0.0 G")
	_pov_height_lbl = _make_pov_stat(hbox, "ALTITUDE", "14 m")

	var exit_b := _make_btn("EXIT POV [ESC]")
	exit_b.add_theme_color_override("font_color", Color(1.0, 0.45, 0.42))
	exit_b.pressed.connect(func() -> void: exit_pov_pressed.emit())
	hbox.add_child(exit_b)


func _make_pov_stat(parent: Control, caption: String, val: String) -> Label:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	var cap := Label.new()
	cap.text = caption
	cap.add_theme_font_size_override("font_size", 10)
	cap.add_theme_color_override("font_color", Color(0.62, 0.78, 0.90))
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(cap)
	var vlbl := Label.new()
	vlbl.text = val
	vlbl.add_theme_font_override("font", _font_bold)
	vlbl.add_theme_font_size_override("font_size", 16)
	vlbl.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	vlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(vlbl)
	parent.add_child(vb)
	return vlbl


func _build_milestones_modal(parent: Control) -> void:
	_milestones_modal = PanelContainer.new()
	_milestones_modal.anchor_left = 0.5
	_milestones_modal.anchor_right = 0.5
	_milestones_modal.anchor_top = 0.5
	_milestones_modal.anchor_bottom = 0.5
	_milestones_modal.offset_left = -230
	_milestones_modal.offset_right = 230
	_milestones_modal.offset_top = -155
	_milestones_modal.offset_bottom = 155
	_milestones_modal.visible = false
	parent.add_child(_milestones_modal)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_milestones_modal.add_child(vb)

	var top := HBoxContainer.new()
	var title := Label.new()
	title.text = "SOLSTICE RIDGE MILESTONES"
	title.add_theme_font_override("font", _font_bold)
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(0.24, 0.88, 1.0))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var close_b := _make_btn("✕")
	close_b.pressed.connect(func() -> void: _milestones_modal.visible = false)
	top.add_child(close_b)
	vb.add_child(top)

	_milestones_vbox = VBoxContainer.new()
	_milestones_vbox.add_theme_constant_override("separation", 8)
	vb.add_child(_milestones_vbox)


func _make_btn(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if DisplayServer.is_touchscreen_available():
		b.custom_minimum_size = Vector2(64, 44)
	return b


func _highlight_speed(active_spd: float) -> void:
	for k in _speed_btns.keys():
		var b: Button = _speed_btns[k]
		b.modulate = Color(0.45, 0.95, 1.0) if is_equal_approx(float(k), active_spd) else Color(1.0, 1.0, 1.0)


func refresh_coaster_list() -> void:
	if _coaster_system == null or _insp_coaster_select == null:
		return
	_suppress_signals = true
	_insp_coaster_select.clear()
	var sel_idx: int = 0
	for i in range(_coaster_system.coasters.size()):
		var c: Dictionary = _coaster_system.coasters[i]
		_insp_coaster_select.add_item(str(c["name"]), int(c["id"]))
		if int(c["id"]) == _coaster_system.selected_coaster_id:
			sel_idx = i
	if _insp_coaster_select.item_count > 0:
		_insp_coaster_select.select(sel_idx)
	_suppress_signals = false


func on_builder_state_changed(is_building: bool) -> void:
	if is_building:
		_active_tab = "coaster"
	_rebuild_tool_tray()
	_update_tab_highlights()


func set_camera_mode_ui(cam_mode: int) -> void:
	var in_pov: bool = (cam_mode == CameraController.MODE_POV)
	_pov_overlay.visible = in_pov
	_bottom_area.visible = not in_pov
	_inspector_wrap.visible = not in_pov
	_feed_panel.visible = not in_pov and not _feed_hidden
	_feed_toggle.visible = not in_pov


func add_park_thought(thought: String) -> void:
	_feed_lines.append("• " + thought)
	while _feed_lines.size() > 3:
		_feed_lines.remove_at(0)
	for i in range(_feed_vbox.get_child_count() - 1, 0, -1):
		_feed_vbox.get_child(i).queue_free()
	for line in _feed_lines:
		var lbl := Label.new()
		lbl.text = line
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.96))
		_feed_vbox.add_child(lbl)


func show_toast(msg: String, duration: float = 3.2) -> void:
	_toast_lbl.text = msg
	_toast_lbl.visible = true
	_toast_timer = duration


func set_muted_label(is_muted: bool) -> void:
	_mute_btn.text = "MUTED" if is_muted else "SFX"


func set_rush_active(active: bool, headline: String = "") -> void:
	if _rush_badge != null:
		_rush_badge.visible = active
	if active and not headline.is_empty():
		show_toast("⚡ " + headline, 4.6)


func sync_time_slider(hour: float) -> void:
	if _time_slider == null:
		return
	_suppress_signals = true
	_time_slider.value = clampf(hour, _time_slider.min_value, _time_slider.max_value)
	_suppress_signals = false


func update_hud_state(
	dt: float,
	econ: EconomyManager,
	guests: GuestManager,
	lighting: LightingRig,
	coasters: CoasterSystem,
	cam_mode: int
) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= dt
		if _toast_timer <= 0.0:
			_toast_lbl.visible = false

	# Top bar counters
	_cash_lbl.text = "$%s" % _format_int(int(econ.park_cash))
	var prof: float = econ.get_hourly_profit()
	_trend_lbl.text = "%s$%d / hr" % ["+" if prof >= 0.0 else "-", absi(int(prof))]
	_trend_lbl.add_theme_color_override("font_color", Color(0.35, 0.94, 0.62) if prof >= 0.0 else Color(0.98, 0.42, 0.38))
	_guests_lbl.text = "%d GUESTS" % guests.guests.size()
	_rating_lbl.text = "★ %.2f" % econ.park_rating
	_time_lbl.text = lighting.get_time_label()

	# Update Inspector for selected coaster
	var c: Dictionary = coasters.get_selected_coaster()
	if not c.is_empty():
		var st: Dictionary = c["stats"]
		var state_names: Array[String] = ["CLOSED", "TESTING", "OPEN"]
		var st_id: int = int(c["state"])
		var circuit_str: String = "CLOSED CIRCUIT" if bool(c["is_closed"]) else "INCOMPLETE TRACK"
		_insp_status_lbl.text = "%s  •  %.0fm TRACK" % [circuit_str, float(st["track_len_m"])]
		_insp_speed_lbl.text = "TOP: %.0f km/h (%.0f mph)" % [float(st["top_speed_kmh"]), float(st["top_speed_mph"])]
		_insp_drop_lbl.text = "MAX DROP: %.1fm   •   AIRTIME: %.1fs" % [float(st["max_drop_m"]), float(st["airtime_s"])]
		_insp_g_lbl.text = "PEAK G: +%.1fG VERT  /  %.1fG LAT" % [float(st["max_vert_g"]), float(st["max_lat_g"])]
		if bool(st["unsafe"]):
			_insp_safety_lbl.text = "⚠ UNSAFE G-FORCE THRESHOLD EXCEEDED"
			_insp_safety_lbl.add_theme_color_override("font_color", Color(1.0, 0.28, 0.25))
		else:
			_insp_safety_lbl.text = "✓ BIOMETRIC SAFETY CERTIFIED  [%s]" % state_names[st_id]
			_insp_safety_lbl.add_theme_color_override("font_color", Color(0.30, 0.94, 0.62))

		_insp_sparkline.set_data(c["sparkline_vg"], c["sparkline_lg"])

		for bkey in _insp_bio_bars.keys():
			(_insp_bio_bars[bkey] as ProgressBar).value = float(st.get(bkey, 50.0))

		for sk in _insp_state_btns.keys():
			(_insp_state_btns[sk] as Button).modulate = Color(0.45, 0.96, 1.0) if int(sk) == st_id else Color(1.0, 1.0, 1.0)
		for tk in _insp_train_btns.keys():
			(_insp_train_btns[tk] as Button).modulate = Color(0.45, 0.96, 1.0) if int(tk) == int(c["train_count"]) else Color(1.0, 1.0, 1.0)

		_suppress_signals = true
		_insp_price_slider.value = float(c["ticket_price"])
		_insp_price_lbl.text = "TICKET: $%d" % int(c["ticket_price"])
		_suppress_signals = false

		# Live POV HUD Overlay
		if cam_mode == CameraController.MODE_POV:
			var telem: Dictionary = coasters.get_lead_train_live_telemetry(int(c["id"]))
			if not telem.is_empty():
				_pov_speed_lbl.text = "%d km/h (%d mph)" % [int(telem["speed_kmh"]), int(telem["speed_mph"])]
				_pov_vg_lbl.text = "%+.1f G" % float(telem["vert_g"])
				_pov_lg_lbl.text = "%+.1f G" % float(telem["lat_g"])
				_pov_height_lbl.text = "%d m" % int(telem["height_m"])

	# Update Milestones modal if open
	if _milestones_modal.visible:
		_refresh_milestones_ui(econ)


func _refresh_milestones_ui(econ: EconomyManager) -> void:
	for ch in _milestones_vbox.get_children():
		ch.queue_free()
	for m in econ.milestones:
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 3)
		var done: bool = bool(m["completed"])
		var row := HBoxContainer.new()
		var tl := Label.new()
		tl.text = ("✓ " if done else "○ ") + str(m["title"])
		tl.add_theme_font_override("font", _font_bold)
		tl.add_theme_font_size_override("font_size", 13)
		tl.add_theme_color_override("font_color", Color(0.32, 0.96, 0.62) if done else Color(0.92, 0.96, 1.0))
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(tl)
		var rw := Label.new()
		rw.text = "+$%s" % _format_int(int(m["reward"]))
		rw.add_theme_font_override("font", _font_bold)
		rw.add_theme_font_size_override("font_size", 12)
		rw.add_theme_color_override("font_color", Color(0.98, 0.82, 0.30))
		row.add_child(rw)
		card.add_child(row)

		var desc := Label.new()
		desc.text = str(m["desc"])
		desc.add_theme_font_size_override("font_size", 11)
		desc.add_theme_color_override("font_color", Color(0.72, 0.80, 0.88))
		card.add_child(desc)

		var bar := ProgressBar.new()
		bar.max_value = 100.0
		bar.value = float(m["progress"]) * 100.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 8)
		card.add_child(bar)
		_milestones_vbox.add_child(card)


func _format_int(val: int) -> String:
	var s: String = str(abs(val))
	var res: String = ""
	var count: int = 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			res = "," + res
		res = s[i] + res
		count += 1
	return ("-" + res) if val < 0 else res
