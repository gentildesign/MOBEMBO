extends Node
## Sounds that belong to no place, the ambience beds, and the voices.

const DIR := "res://assets/audio/"
## What people say, in Lingala, and its French subtitle.
const LINES := {
	"salut_1": ["Mbote na yo, capita !", "Bonjour à toi, capitaine !"], "salut_2": ["Mbote ! Boni ?", "Salut ! Ça va ?"], "salut_3": ["Mbote ndeko, sango nini ?", "Salut frère, quelles nouvelles ?"],
	"embarque_1": ["Tokei ! Bato nyonso bamati ?", "On y va ! Tout le monde est monté ?"], "embarque_2": ["Papa, tozali kokende na Brazza. Malembe malembe !", "Papa, on va à Brazza. Doucement, doucement !"],
	"arrive_1": ["Tokomi ! Merci mingi, capita.", "On est arrivés ! Merci beaucoup, capitaine."], "arrive_2": ["Merci mingi, Nzambe apambola yo !", "Merci beaucoup, que Dieu te bénisse !"],
	"vite_1": ["Malembe ! Mai ezali makasi !", "Doucement ! L'eau est forte !"], "choc_1": ["Eh ! Keba, capita ! Keba !", "Eh ! Attention, capitaine ! Attention !"], "choc_2": ["Mama na ngai ! Keba na bwato !", "Ma mère ! Attention à la pirogue !"],
	"peche_1": ["Mbisi ebele lelo !", "Beaucoup de poisson aujourd'hui !"], "peche_2": ["Benda monyama ! Benda, benda !", "Tire le filet ! Tire, tire !"], "peche_3": ["Mbisi eza te awa. Toluka esika mosusu.", "Pas de poisson ici. Cherchons ailleurs."],
	"marche_1": ["Mbisi ya sika ! Yaka kosomba !", "Poisson frais ! Venez acheter !"], "marche_2": ["Makemba ! Pondu ! Fufu ya malonga !", "Bananes plantains ! Pondu ! Du bon fufu !"], "marche_3": ["Mai ya malili ! Mai ya pio !", "De l'eau fraîche ! De l'eau bien froide !"], "marche_4": ["Brazza, Brazza, Brazza !", "Encore deux places, on y va !"],
	"mission_1": ["", "Capitaine, j'ai des voyageurs pour l'autre rive. Vous partez ?"], "mission_2": ["", "Doucement avec la marchandise, le fleuve ne pardonne pas."], "course_1": ["Mosala ebandi !", "Prêts ? Le travail commence !"], "panne_1": ["Essence esili, capita...", "Plus d'essence, capitaine..."]}

var _beds := {}
var _voice: AudioStreamPlayer
var _music: AudioStreamPlayer
var _last_voice := -99.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b: String in ["clapot", "vent", "oiseaux", "nuit", "pluie", "sillage", "foule"]:
		var p := AudioStreamPlayer.new()
		p.stream = looped(b)
		p.bus = "Ambiance"
		p.volume_db = -80
		add_child(p)
		_beds[b] = p
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Voix"
	add_child(_voice)
	_music = AudioStreamPlayer.new()
	_music.bus = "Musique"
	_music.stream = looped("likembe")
	_music.volume_db = -80
	add_child(_music)
	apply_settings.call_deferred()

static func looped(n: String) -> AudioStream:
	var s: AudioStreamOggVorbis = load(DIR + n + ".ogg")
	s.loop = true
	return s

func apply_settings() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(clampf(Game.settings.volume, 0.0001, 1)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Voix"), linear_to_db(clampf(Game.settings.voices, 0.0001, 1)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Musique"), linear_to_db(clampf(Game.settings.music, 0.0001, 1)) - 6.0)

## Sets the level of an ambience bed, 0 to 1. It slides there.
var _goal := {}
func bed(n: String, level: float) -> void:
	_goal[n] = level

func _process(dt: float) -> void:
	for n: String in _beds:
		_slide(_beds[n], _goal.get(n, 0.0), dt * 0.7)
	_slide(_music, _goal.get("likembe", 0.0), dt * 0.4)

func _slide(p: AudioStreamPlayer, goal: float, step: float) -> void:
	var v := move_toward(db_to_linear(p.volume_db), goal, step)
	p.volume_db = linear_to_db(maxf(v, 0.0001))
	if v > 0.001 and not p.playing:
		p.play(randf() * 4.0)
	elif v <= 0.001 and p.playing:
		p.stop()

func play(n: String, db := 0.0, pitch := 1.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = load(DIR + n + ".ogg")
	p.volume_db = db
	p.pitch_scale = pitch
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()

func play_at(n: String, at: Vector3, db := 0.0, pitch := 1.0, reach := 220.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = load(DIR + n + ".ogg")
	p.volume_db = db
	p.pitch_scale = pitch
	p.unit_size = 12.0
	p.max_distance = reach
	p.finished.connect(p.queue_free)
	get_tree().current_scene.add_child(p)
	p.global_position = at
	p.play()

## A line of dialogue with its subtitle. Lines do not talk over each other.
func say(n: String, who := "", force := false) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if _voice.playing or (not force and now - _last_voice < 7.0):
		return
	_last_voice = now
	_voice.stream = load(DIR + "voix/" + n + ".ogg")
	_voice.play()
	Game.said.emit(who, LINES[n][0], LINES[n][1])
