extends AudioStreamPlayer3D

const Synth := preload("res://scripts/audio/synth.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const REACH := 58.0
const RATE := 24000
const DURATION := 8.0
const FOLD := .75

func _ready() -> void:
	name = "RumorDeCascada"
	Sfx.ensure_buses()
	bus = &"Ambiente"
	volume_db = -17.
	max_db = -17.
	unit_size = 11.
	max_distance = REACH
	attenuation_model = ATTENUATION_INVERSE_DISTANCE
	attenuation_filter_cutoff_hz = 3900.
	attenuation_filter_db = -13.
	panning_strength = .85
	doppler_tracking = DOPPLER_TRACKING_DISABLED
	var audible := not Sfx.silent_host()
	if audible:
		stream = make_loop()
	set_process(audible)

func _process(_dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		update_listener(camera.global_position)

func update_listener(listener: Vector3) -> void:
	if listener.distance_squared_to(global_position) >= REACH * REACH:
		if playing:
			stop()
		return
	if not playing:
		if stream == null:
			stream = make_loop()
		play()

static func make_loop() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 783654
	var synth := Synth.new()
	synth.rate = RATE
	var count := int(RATE * (DURATION + FOLD))
	var body := PackedFloat32Array()
	var splash := PackedFloat32Array()
	body.resize(count)
	splash.resize(count)
	for i in range(count):
		body[i] = rng.randf_range(-1., 1.)
		splash[i] = rng.randf_range(-1., 1.)
	synth.bandpass(body, 410., .53)
	synth.bandpass(splash, 1960., .65)
	for i in range(count):
		var phase := TAU * float(i) / RATE
		var churn := .74 + .13 * sin(phase * 1.44) + .09 * sin(phase * 3.27 + .7)
		body[i] = body[i] * churn + splash[i] * (.48 + .14 * sin(phase * 4.63))
	var seam := synth.loopify(body, DURATION)
	Synth.normalize(seam, .72)
	return synth.to_stream(seam, true)
