class_name MainMenu
extends Control
## Main menu and pause, over the living river.

signal sail(fresh: bool)
signal explore(landing: String, boat: String, hour: float, weather: int)
signal compete(m: MissionSpec)
signal resume
signal to_title
signal tow
signal settings_changed

var landings := {}
var paused := false
var _nav := Look.column(4)
var _page := PanelContainer.new()
var _title: Label
var _sub: Label
var _shade := TextureRect.new()

func _ready() -> void:
	theme = Look.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color(0.02, 0.05, 0.06, 0.88))
	g.gradient.set_color(1, Color(0.02, 0.05, 0.06, 0.0))
	_shade.texture = g
	_shade.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	_shade.offset_right = 1000
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(_shade)
	var v := Look.column(0)
	v.position = Vector2(88, 96)
	add_child(v)
	_title = Look.label("MOBEMBO", 148, Look.CREAM, Look.TITLE)
	_title.add_theme_constant_override("line_spacing", -30)
	v.add_child(_title)
	_sub = Look.label("Le voyage, sur le fleuve Congo", 24, Look.CREAM)
	v.add_child(_sub)
	_nav.position = Vector2(82, 370)
	_nav.custom_minimum_size.x = 330
	add_child(_nav)
	_page.position = Vector2(480, 300)
	_page.add_theme_stylebox_override("panel", Look.box(Color(Look.PANEL, 0.95), 4, 28))
	add_child(_page)
	hide()

func open(pause: bool) -> void:
	paused = pause
	_title.text = "PAUSE" if pause else "MOBEMBO"
	_sub.visible = not pause
	_page.hide()
	show()
	Look.clear(_nav)
	if pause:
		_item("Reprendre", func() -> void: resume.emit())
		_item("Commandes", _controls)
		_item("Réglages", _settings)
		_item("Se faire remorquer", _tow_page)
		_item("Menu principal", func() -> void: to_title.emit())
	else:
		if Game.has_save():
			_item("Continuer", func() -> void: sail.emit(false))
			_item("Nouvelle partie", _fresh)
		else:
			_item("Prendre le fleuve", func() -> void: sail.emit(true))
		_item("Exploration libre", _explore)
		_item("Compétitions", _races)
		_item("Commandes", _controls)
		_item("Réglages", _settings)
		_item("Crédits", _credits)
		_item("Quitter", func() -> void: get_tree().quit())
	Look.focus_first(_nav)

func _item(text: String, act: Callable) -> void:
	var b := Look.button(text, act)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", Look.HEAD)
	b.add_theme_font_size_override("font_size", 32)
	b.add_theme_stylebox_override("normal", Look.box(Color.TRANSPARENT, 3, 8))
	b.add_theme_stylebox_override("hover", Look.box(Color(1, 0.95, 0.82, 0.13), 3, 8))
	b.add_theme_stylebox_override("focus", Look.box(Color.TRANSPARENT, 0, 8, Look.OCHRE, 4))
	_nav.add_child(b)

func _open_page(title: String) -> VBoxContainer:
	Look.clear(_page)
	var v := Look.column(12)
	v.custom_minimum_size.x = 640
	_page.add_child(v)
	v.add_child(Look.label(title, 38, Look.CREAM, Look.TITLE))
	_page.show()
	_page.reset_size()
	_fit.call_deferred()
	return v

func _fit() -> void:
	_page.reset_size()
	_page.position.y = clampf(300.0, 40.0, maxf(40.0, size.y - _page.size.y - 40.0))

func _fresh() -> void:
	var v := _open_page("Nouvelle partie")
	v.add_child(Look.prose("Votre argent, vos bateaux et vos contrats actuels seront effacés.", 19))
	v.add_child(Look.button("Effacer et recommencer", func() -> void: sail.emit(true), true))

func _choice(names: Array) -> OptionButton:
	var o := OptionButton.new()
	for n: String in names:
		o.add_item(n)
	o.custom_minimum_size.x = 340
	return o

func _pair(v: Control, name_: String, c: Control) -> void:
	var h := Look.row()
	var l := Look.label(name_, 19, Look.DIM)
	l.custom_minimum_size.x = 220
	h.add_child(l)
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(c)
	v.add_child(h)

func _explore() -> void:
	var v := _open_page("Exploration libre")
	var ids := landings.keys()
	var from := _choice(ids.map(func(i: String) -> String: return "%s, %s" % [landings[i].title, landings[i].city]))
	var boats := Game.owned.keys()
	var which := _choice(boats.map(func(i: String) -> String: return Game.boats[i].title))
	which.selected = maxi(0, boats.find(Game.boat))
	var hours := [6.1, 9.0, 13.0, 17.4, 21.0]
	var when := _choice(["Aube", "Matin", "Plein midi", "Fin d'après-midi", "Nuit"])
	when.selected = 1
	var sky := _choice(["Ciel clair", "Nuageux", "Brume", "Orage"])
	_pair(v, "Départ", from)
	_pair(v, "Embarcation", which)
	_pair(v, "Heure", when)
	_pair(v, "Temps", sky)
	v.add_child(Look.button("Larguer les amarres", func() -> void:
		explore.emit(ids[from.selected], boats[which.selected], hours[when.selected], sky.selected), true))

func _races() -> void:
	var v := _open_page("Compétitions")
	for m in Game.missions:
		if m.kind != MissionSpec.Kind.RACE:
			continue
		var h := Look.row()
		h.add_child(Look.label(m.title, 25, Look.CREAM, Look.HEAD))
		h.add_child(Look.spring())
		h.add_child(Look.button("Courir", func() -> void: compete.emit(m), true))
		v.add_child(h)
		var n := 1
		for r: Array in Game.records.get(String(m.id), []):
			var me: bool = r[0] == "Vous"
			var line := Look.row()
			var c := Look.OCHRE if me else Look.DIM
			line.add_child(Look.label("%d.  %s" % [n, r[0]], 18, c))
			line.add_child(Look.spring())
			line.add_child(Look.label(("%d:%04.1f" % [int(r[1]) / 60, fmod(r[1], 60.0)]).replace(".", ","), 18, c))
			v.add_child(line)
			n += 1

func _controls() -> void:
	var v := _open_page("Commandes")
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 34)
	v.add_child(g)
	for q: Array in [["Gaz avant, arrière", "throttle_up", "throttle_down", "Gâchettes"], ["Barre", "helm_left", "helm_right", "Stick gauche"], ["Moteur", "engine", "", "B"],
		["Accoster, larguer", "interact", "", "A"], ["Filet", "net", "", "Croix haut"], ["Ligne", "line", "", "Croix bas"], ["Haler, ferrer", "fish_action", "", "X"],
		["Carte", "map", "", "Select"], ["Vue", "camera", "", "Y"], ["Corne", "horn", "", "Croix gauche"], ["Lampe", "lights", "", "Croix droite"], ["Pause", "pause", "", "Start"]]:
		g.add_child(Look.label(q[0], 18, Look.DIM))
		g.add_child(Look.label(Look.key(q[1]) + (" / " + Look.key(q[2]) if q[2] != "" else ""), 18, Look.CREAM, Look.STRONG))
		g.add_child(Look.label(q[3], 18, Look.DIM))
	v.add_child(Look.prose("Souris, bouton enfoncé : regarder autour. Molette : s'éloigner. Les gaz restent où vous les laissez, comme sur un vrai moteur."))

func _settings() -> void:
	var v := _open_page("Réglages")
	var q := _choice(Quality.NAMES)
	q.selected = Game.settings.quality
	q.item_selected.connect(func(i: int) -> void: _keep("quality", i))
	_pair(v, "Image", q)
	for s: Array in [["Volume général", "volume"], ["Voix", "voices"], ["Musique", "music"]]:
		var h := HSlider.new()
		h.max_value = 1.0
		h.step = 0.05
		h.value = Game.settings[s[1]]
		h.custom_minimum_size.y = 28
		h.value_changed.connect(func(x: float) -> void: _keep(s[1], x))
		_pair(v, s[0], h)
	for s: Array in [["Plein écran", "fullscreen"], ["Démarrage automatique du moteur", "assist"]]:
		var b := _choice(["Non", "Oui"])
		b.selected = int(Game.settings[s[1]])
		b.item_selected.connect(func(i: int) -> void: _keep(s[1], i == 1))
		_pair(v, s[0], b)

func _keep(k: String, x: Variant) -> void:
	Game.settings[k] = x
	Snd.apply_settings()
	settings_changed.emit()

func _tow_page() -> void:
	var v := _open_page("Se faire remorquer")
	v.add_child(Look.prose("Une pirogue vous ramène au débarcadère le plus proche. 8 000 FC, ou ce qu'il vous reste. Le contrat en cours est perdu.", 19))
	v.add_child(Look.button("Appeler", func() -> void: tow.emit(), true))

func _credits() -> void:
	var v := _open_page("Crédits")
	v.add_child(Look.prose("Développé avec ML Engine, sur la base de Godot Engine (licence MIT).\n\nRives, bâtiments et routes : © les contributeurs d'OpenStreetMap, licence ODbL.\nRelief : SRTM, NASA, par Terrain Tiles.\nMatières : Poly Haven, CC0. Personnages : MakeHuman, CC0.\nPolices : Barlow, SIL OFL. Voix : synthèse ElevenLabs.\n\nLes profondeurs du fleuve sont une estimation. Cette carte ne sert pas à naviguer.", 18, Look.CREAM, 600))
