class_name GForceSparkline
extends Control

## Real-time custom-drawn G-Force telemetry chart plotting live scrolling
## Vertical G (cyan) and Lateral G (amber) curves with crisp reference gridlines,
## threshold markers (+5.0G / +3.0G / +1.0G / 0.0G / -1.0G), shaded fill, and live head dots.

var vg_data: PackedFloat32Array = PackedFloat32Array()
var lg_data: PackedFloat32Array = PackedFloat32Array()
var _font: Font


func _ready() -> void:
	custom_minimum_size = Vector2(244, 68)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = load("res://assets/fonts/ChakraPetch-Regular.ttf")


func set_data(vg: PackedFloat32Array, lg: PackedFloat32Array) -> void:
	vg_data = vg
	lg_data = lg
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 16.0 or h < 16.0:
		return

	var plot_l: float = 26.0
	var plot_r: float = w - 4.0
	var plot_w: float = maxf(plot_r - plot_l, 10.0)

	# Dark telemetry oscilloscope backdrop & crisp frame
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.025, 0.045, 0.075, 0.86), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.24, 0.52, 0.70, 0.42), false, 1.0)

	# Vertical time-tick gridlines
	for gx in range(1, 6):
		var tx: float = plot_l + plot_w * (float(gx) / 6.0)
		draw_line(Vector2(tx, 3.0), Vector2(tx, h - 3.0), Color(0.30, 0.46, 0.60, 0.14), 1.0)

	# Horizontal G-force reference gridlines
	var refs: Array = [
		[5.0, "+5G", Color(0.98, 0.25, 0.24, 0.50)],
		[3.0, "+3G", Color(0.42, 0.58, 0.72, 0.20)],
		[1.0, "+1G", Color(0.24, 0.82, 0.48, 0.36)],
		[0.0, "0G", Color(0.55, 0.68, 0.80, 0.28)],
		[-1.0, "-1G", Color(0.32, 0.62, 0.86, 0.22)],
	]
	for r in refs:
		var gy: float = _g_to_y(float(r[0]), h)
		var col: Color = r[2]
		draw_line(Vector2(plot_l, gy), Vector2(plot_r, gy), col, 1.0)
		if _font != null:
			draw_string(_font, Vector2(2.0, gy + 3.0), str(r[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, col.lightened(0.35))

	# Compact top-right color legend
	if _font != null:
		draw_string(_font, Vector2(plot_r - 68.0, 10.0), "VERT", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.18, 0.90, 1.0, 0.95))
		draw_string(_font, Vector2(plot_r - 34.0, 10.0), "LAT", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.98, 0.70, 0.22, 0.95))

	var count: int = vg_data.size()
	if count < 2:
		return

	var pts_v := PackedVector2Array()
	var pts_l := PackedVector2Array()
	var inv: float = plot_w / float(maxi(count - 1, 1))
	for i in range(count):
		var x: float = plot_l + float(i) * inv
		pts_v.append(Vector2(x, _g_to_y(vg_data[i], h)))
		pts_l.append(Vector2(x, _g_to_y(absf(lg_data[i]), h)))

	# Subtle shaded area under Vertical G curve down to chart bottom (guaranteed non-self-intersecting)
	var y_bottom: float = h - 5.0
	var poly_v := PackedVector2Array()
	poly_v.append(Vector2(pts_v[0].x, y_bottom))
	for pt in pts_v:
		poly_v.append(Vector2(pt.x, minf(pt.y, y_bottom - 0.5)))
	poly_v.append(Vector2(pts_v[pts_v.size() - 1].x, y_bottom))
	draw_colored_polygon(poly_v, Color(0.14, 0.82, 0.98, 0.12))

	# Crisp anti-aliased Lateral G (amber) & Vertical G (cyan) polylines
	draw_polyline(pts_l, Color(0.98, 0.70, 0.20, 0.92), 1.75, true)
	draw_polyline(pts_v, Color(0.16, 0.90, 1.0, 0.98), 2.1, true)

	# Glowing live leading-edge indicator dots
	var head_l: Vector2 = pts_l[pts_l.size() - 1]
	var head_v: Vector2 = pts_v[pts_v.size() - 1]
	draw_circle(head_l, 2.8, Color(1.0, 0.78, 0.30, 1.0))
	draw_circle(head_v, 3.2, Color(0.30, 0.95, 1.0, 1.0))


func _g_to_y(g: float, h: float) -> float:
	# Maps [-1.5G .. +5.5G] into [h-5 .. 5]
	var t: float = clampf((g + 1.5) / 7.0, 0.0, 1.0)
	return lerpf(h - 5.0, 5.0, t)
