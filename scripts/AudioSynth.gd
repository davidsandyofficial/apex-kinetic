class_name AudioSynth
extends Node

## WebGL2-safe procedural audio mix combining ambient background music with synthesized
## 16-bit PCM AudioStreamWAV mechanical coaster buffers:
## - Distinct rhythmic chain-lift pawl-and-ratchet clack (speed-pitched)
## - Speed-scaled tubular steel rail roar & wheel rumble
## - Pneumatic station & brake-run air-release hiss
## - Subtle stereo-textured wind rush in First-Person POV mode
## - Rising electromagnetic LSM launch hum
## All sounds strictly respect the Mute toggle and unlock cleanly on first web input.

const MIX_RATE: int = 22050

var bgm_player: AudioStreamPlayer
var rail_roar_player: AudioStreamPlayer
var chain_clack_player: AudioStreamPlayer
var lsm_hum_player: AudioStreamPlayer
var wind_rush_player: AudioStreamPlayer
var brake_hiss_player: AudioStreamPlayer
var ui_click_player: AudioStreamPlayer
var cash_chime_player: AudioStreamPlayer

var muted: bool = false
var _started_bgm: bool = false
var _brake_cooldown: float = 0.0
var _prev_seg_type: int = -1


func _ready() -> void:
	# Ambient music & crisp UI chimes from imported assets
	bgm_player = _make_file_player("res://assets/audio/solstice_ridge_bgm.ogg", -11.5, true)
	ui_click_player = _make_file_player("res://assets/audio/ui_click.wav", -10.0, false)
	cash_chime_player = _make_file_player("res://assets/audio/cash_chime.wav", -9.0, false)

	# Web-safe procedurally synthesized 16-bit PCM AudioStreamWAV coaster buffers
	chain_clack_player = _make_stream_player(_synth_chain_lift_clack(), -40.0)
	rail_roar_player = _make_stream_player(_synth_steel_rail_roar(), -40.0)
	lsm_hum_player = _make_stream_player(_synth_lsm_launch_hum(), -40.0)
	wind_rush_player = _make_stream_player(_synth_pov_wind_rush(), -40.0)
	brake_hiss_player = _make_stream_player(_synth_pneumatic_brake_hiss(), -13.0)

	# Defer scene-entry BGM start by 2 frames to avoid opening-frame decode hitches
	_start_bgm_deferred()


func _make_file_player(path: String, vol_db: float, looping: bool) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var stream: AudioStream = load(path)
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		if looping:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * wav.mix_rate)
	elif stream is AudioStreamOggVorbis:
		var ogg := stream as AudioStreamOggVorbis
		ogg.loop = looping
	p.stream = stream
	p.volume_db = vol_db
	p.autoplay = false
	add_child(p)
	return p


func _make_stream_player(stream: AudioStreamWAV, vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = vol_db
	p.autoplay = false
	add_child(p)
	return p


func _build_wav(samples: PackedFloat32Array, looping: bool) -> AudioStreamWAV:
	var count: int = samples.size()
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in range(count):
		var s: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		bytes.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = bytes
	if looping:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = count
	return wav


func _synth_chain_lift_clack() -> AudioStreamWAV:
	## Distinct rhythmic anti-rollback pawl-and-ratchet clack (4 metallic clacks per 1.0s loop).
	var n: int = MIX_RATE
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 10421
	var clacks_per_loop: int = 4
	var clack_period: float = float(n) / float(clacks_per_loop)

	for i in range(n):
		var local_i: float = fposmod(float(i), clack_period)
		var t: float = local_i / float(MIX_RATE)
		var val: float = 0.0
		# Primary metallic pawl impact (sharp attack + damped dual-mode steel ring)
		if t < 0.065:
			var env: float = exp(-t * 62.0)
			var click: float = (rng.randf_range(-1.0, 1.0) * 0.48) * exp(-t * 190.0)
			var ring: float = sin(TAU * 1380.0 * t) * 0.42 + sin(TAU * 2760.0 * t) * 0.24 + sin(TAU * 420.0 * t) * 0.22
			val += (click + ring) * env * 0.78
		# Secondary mechanical chain-link rattle 32ms later
		var t2: float = t - 0.032
		if t2 >= 0.0 and t2 < 0.045:
			var env2: float = exp(-t2 * 95.0)
			var ring2: float = sin(TAU * 1920.0 * t2) * 0.28 + rng.randf_range(-1.0, 1.0) * 0.16
			val += ring2 * env2 * 0.38
		# Subtle low-frequency lift motor chain hum
		var loop_t: float = float(i) / float(MIX_RATE)
		val += sin(TAU * 64.0 * loop_t) * 0.055
		buf[i] = clampf(val, -0.95, 0.95)
	return _build_wav(buf, true)


func _synth_steel_rail_roar() -> AudioStreamWAV:
	## Deep tubular steel coaster rail roar: resonant box-spine harmonics + band-filtered wheel rumble.
	var n: int = MIX_RATE * 2
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20813
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp_prev: float = 0.0

	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var white: float = rng.randf_range(-1.0, 1.0)
		# Two-pole lowpass + subtle highpass for smooth band-limited wheel-on-steel rumble
		lp1 = lerpf(lp1, white, 0.14)
		lp2 = lerpf(lp2, lp1, 0.18)
		var rumble: float = lp2 - hp_prev * 0.65
		hp_prev = lerpf(hp_prev, lp2, 0.04)

		# Hollow tubular steel box-spine resonance (integer cycles in 2.0s for clickless loop)
		var steel_tone: float = (
			sin(TAU * 92.0 * t) * 0.20 +
			sin(TAU * 154.0 * t) * 0.14 +
			sin(TAU * 238.0 * t) * 0.09
		)
		# Subtle rail-joint cadence (3 joints per 2.0s)
		var joint_mod: float = 0.88 + 0.12 * sin(TAU * 1.5 * t)
		var sample: float = (rumble * 1.65 + steel_tone) * joint_mod * 0.55
		buf[i] = clampf(sample, -0.92, 0.92)

	# Crossfade loop edges slightly for guaranteed click-free wrap
	var fade_n: int = 512
	for k in range(fade_n):
		var a: float = float(k) / float(fade_n)
		var tail_idx: int = n - fade_n + k
		var blended: float = lerpf(buf[tail_idx], buf[k], a)
		buf[k] = blended
		buf[tail_idx] = blended
	return _build_wav(buf, true)


func _synth_pneumatic_brake_hiss() -> AudioStreamWAV:
	## Authentic pneumatic air-brake release hiss (sharp valve pop + decaying high-frequency air spray).
	var n: int = int(float(MIX_RATE) * 0.92)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31907
	var prev_w: float = 0.0
	var lp: float = 0.0

	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var white: float = rng.randf_range(-1.0, 1.0)
		# High-passed airy hiss shaped by a gentle lowpass ceiling
		var hp: float = white - prev_w * 0.72
		prev_w = white
		lp = lerpf(lp, hp, 0.52)

		var attack: float = clampf(t / 0.018, 0.0, 1.0)
		var decay: float = exp(-t * 3.8)
		var valve_pop: float = sin(TAU * 320.0 * t) * exp(-t * 58.0) * 0.35
		var hiss: float = lp * attack * decay * 0.72
		buf[i] = clampf(valve_pop + hiss, -0.95, 0.95)
	return _build_wav(buf, false)


func _synth_pov_wind_rush() -> AudioStreamWAV:
	## Silky First-Person POV wind rush: softly modulated airflow turbulence.
	var n: int = MIX_RATE * 2
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 44711
	var lp1: float = 0.0
	var lp2: float = 0.0

	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var white: float = rng.randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, white, 0.11)
		lp2 = lerpf(lp2, lp1, 0.16)
		var gust: float = 0.78 + 0.22 * sin(TAU * 0.5 * t)
		var whistle: float = sin(TAU * 410.0 * t) * 0.035 * (0.5 + 0.5 * sin(TAU * 1.0 * t))
		buf[i] = clampf((lp2 * 1.55 + whistle) * gust * 0.52, -0.9, 0.9)

	var fade_n: int = 512
	for k in range(fade_n):
		var a: float = float(k) / float(fade_n)
		var tail_idx: int = n - fade_n + k
		var blended: float = lerpf(buf[tail_idx], buf[k], a)
		buf[k] = blended
		buf[tail_idx] = blended
	return _build_wav(buf, true)


func _synth_lsm_launch_hum() -> AudioStreamWAV:
	## Clean electromagnetic LSM linear synchronous motor stator hum.
	var n: int = MIX_RATE
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t: float = float(i) / float(MIX_RATE)
		var v: float = (
			sin(TAU * 120.0 * t) * 0.34 +
			sin(TAU * 240.0 * t) * 0.24 +
			sin(TAU * 360.0 * t) * 0.14 +
			sin(TAU * 480.0 * t) * 0.08
		)
		buf[i] = clampf(v * 0.65, -0.9, 0.9)
	return _build_wav(buf, true)


func _start_bgm_deferred() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree():
		return
	if not muted and bgm_player.stream != null and not bgm_player.playing:
		bgm_player.play()
		_started_bgm = true


func _input(event: InputEvent) -> void:
	## Unlock browser / iOS Safari WebAudio on first user gesture
	if muted:
		return
	if event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch:
		if bgm_player != null and bgm_player.stream != null and not bgm_player.playing:
			bgm_player.play()
			_started_bgm = true


func toggle_mute() -> bool:
	muted = not muted
	if muted:
		for p in [
			bgm_player, rail_roar_player, chain_clack_player, lsm_hum_player,
			wind_rush_player, brake_hiss_player, ui_click_player, cash_chime_player
		]:
			if p != null and p.playing:
				p.stop()
	else:
		if bgm_player != null and bgm_player.stream != null:
			bgm_player.play()
	return muted


func play_ui_click() -> void:
	if muted or ui_click_player == null or not is_inside_tree():
		return
	ui_click_player.pitch_scale = randf_range(0.96, 1.05)
	ui_click_player.play()


func play_cash_chime() -> void:
	if muted or cash_chime_player == null or not is_inside_tree():
		return
	cash_chime_player.play()


func update_coaster_audio(dt: float, active_pov: bool, speed_ms: float, seg_type: int, is_moving: bool) -> void:
	## Modulates velocity-pitched rail roar, rhythmic chain lift clack, LSM launch hum,
	## POV wind rush, and pneumatic station/brake-run hiss based on live train physics.
	_brake_cooldown = maxf(0.0, _brake_cooldown - dt)
	if muted or not is_inside_tree():
		_prev_seg_type = seg_type
		return

	var presence: float = 1.0 if active_pov else 0.28
	if not is_moving:
		presence = 0.0

	# Speed-scaled steel rail roar (louder & higher pitched during fast dives)
	var speed_norm: float = clampf(speed_ms / 34.0, 0.0, 1.35)
	var roar_gain: float = presence * clampf(smoothstep(2.5, 28.0, speed_ms) * 0.96, 0.0, 1.0)
	_set_loop_level(rail_roar_player, roar_gain, -10.5, lerpf(0.64, 1.62, clampf(speed_norm, 0.0, 1.0)))

	# Subtle wind rush in First-Person POV mode
	var wind_gain: float = (1.0 if (active_pov and is_moving) else 0.0) * smoothstep(9.0, 31.0, speed_ms)
	_set_loop_level(wind_rush_player, wind_gain, -12.5, lerpf(0.82, 1.48, clampf(speed_norm, 0.0, 1.0)))

	# Distinct rhythmic chain-lift clack (SEG_CHAIN_LIFT == 1)
	var chain_gain: float = presence * (1.0 if (seg_type == 1 and speed_ms > 1.0) else 0.0)
	_set_loop_level(chain_clack_player, chain_gain, -9.5, clampf(speed_ms / 5.8, 0.68, 1.42))

	# LSM launch rising harmonic hum (SEG_LSM_LAUNCH == 2)
	var lsm_gain: float = presence * (1.0 if (seg_type == 2 and speed_ms > 1.8) else 0.0)
	_set_loop_level(lsm_hum_player, lsm_gain, -10.5, lerpf(0.72, 1.90, clampf(speed_norm, 0.0, 1.0)))

	# Pneumatic brake hiss when entering brake run (SEG_BRAKE_RUN == 4) or arriving in station (SEG_STATION == 3)
	var entered_brake: bool = (seg_type == 4 and is_moving and speed_ms > 6.5)
	var entered_station: bool = (seg_type == 3 and _prev_seg_type == 4)
	if (entered_brake or entered_station) and _brake_cooldown <= 0.0 and (active_pov or presence > 0.15):
		brake_hiss_player.volume_db = -10.5 if active_pov else -18.5
		brake_hiss_player.pitch_scale = randf_range(0.95, 1.06)
		brake_hiss_player.play()
		_brake_cooldown = 3.0

	_prev_seg_type = seg_type

	# Duck BGM slightly during high-speed POV rides
	if bgm_player != null:
		var target_bgm_db: float = -16.5 if active_pov else -11.5
		bgm_player.volume_db = lerpf(bgm_player.volume_db, target_bgm_db, minf(dt * 4.0, 1.0))


func _set_loop_level(player: AudioStreamPlayer, gain: float, max_db: float, pitch: float) -> void:
	if player == null or player.stream == null:
		return
	if gain <= 0.02:
		if player.playing:
			player.stop()
		return
	if not player.playing:
		player.play()
	player.volume_db = lerpf(-38.0, max_db, gain)
	player.pitch_scale = clampf(pitch, 0.5, 2.2)
