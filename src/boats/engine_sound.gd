class_name EngineSound
extends AudioStreamPlayer3D
## The voice of an engine: pitch and level follow the power.
var boat: Boat
func _ready() -> void:
	boat = get_parent()
	stream = load(boat.spec.engine_sound)
	(stream as AudioStreamOggVorbis).loop = true
	bus = "Moteur"
	unit_size = 9.0
	max_distance = 650.0
	attenuation_filter_cutoff_hz = 7000.0
	doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	position = Vector3(0, 0.8, boat.spec.length * 0.48)
	volume_db = -60
func _process(dt: float) -> void:
	var on := boat.engine_on
	if on and not playing:
		play(randf() * 2.0)
	var p := absf(boat.power)
	pitch_scale = lerpf(pitch_scale, boat.spec.engine_pitch * (0.52 + 0.78 * p + 0.05 * boat.weed), dt * 5.0)
	volume_db = lerpf(volume_db, (-13.0 + 13.0 * sqrt(p)) if on else -60.0, dt * 5.0)
	if not on and volume_db < -50.0 and playing:
		stop()
