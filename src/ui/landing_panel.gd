class_name LandingPanel
extends Control
## Ashore: contracts, market, boats and workshop. Every line does something.

signal closed
signal boat_changed

var landing: Landing
var missions: MissionManager
var boat: Boat

var _tab := 0
var _tabs := Look.row(6)
var _body := Look.column(8)
var _title: Label
var _where: Label
var _purse: Label
var _scroll := ScrollContainer.new()

const PAINTS := {"Bleu fleuve": Color(0.10, 0.36, 0.62), "Vermillon": Color(0.72, 0.14, 0.10), "Safran": Color(0.90, 0.66, 0.10), "Vert palme": Color(0.12, 0.44, 0.26), "Crème": Color(0.88, 0.87, 0.80), "Turquoise": Color(0.10, 0.48, 0.52)}

func _ready() -> void:
	theme = Look.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	p.offset_right = 720
	p.add_theme_stylebox_override("panel", Look.box(Color(Look.PANEL, 0.95), 0, 34))
	add_child(p)
	var v := Look.column(14)
	p.add_child(v)
	_where = Look.label("", 17, Look.OCHRE, Look.STRONG)
	_title = Look.label("", 52, Look.CREAM, Look.TITLE)
	_purse = Look.label("", 22, Look.CREAM, Look.HEAD)
	v.add_child(_where)
	v.add_child(_title)
	v.add_child(_purse)
	v.add_child(_tabs)
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	v.add_child(_scroll)
	_body.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	v.add_child(Look.button("Retour au bateau", func() -> void: closed.emit(), true))
	hide()

func open(l: Landing, m: MissionManager, b: Boat) -> void:
	landing = l
	missions = m
	boat = b
	_tab = 0
	show()
	refresh()

func refresh() -> void:
	_where.text = landing.city
	_title.text = landing.title
	_purse.text = "%s FC    %s, niveau %d" % [Game.fc(Game.money), Game.rank(), Game.level()]
	Look.clear(_tabs)
	var names := ["Contrats", "Marché", "Atelier", "Flotte"]
	for i in names.size():
		if i >= 2 and not landing.has_garage and i == 3:
			continue
		var b := Look.button(names[i], func() -> void:
			_tab = i
			refresh())
		if i == _tab:
			b.add_theme_stylebox_override("normal", Look.box(Color(1, 0.95, 0.82, 0.24), 3, 12))
		_tabs.add_child(b)
	Look.clear(_body)
	match _tab:
		0: _contracts()
		1: _market()
		2: _workshop()
		3: _fleet()
	Look.focus_first(_body)

func _line(title: String, note: String, action: String, act: Callable, why := "") -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Look.box(Color(1, 0.95, 0.82, 0.05), 3, 14))
	var h := Look.row(16)
	p.add_child(h)
	var v := Look.column(2)
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(Look.prose(title, 21, Look.CREAM, 380))
	if note != "":
		v.add_child(Look.prose(note, 17, Look.DIM, 380))
	if why != "":
		v.add_child(Look.prose(why, 16, Look.RED, 380))
	if action != "":
		var b := Look.button(action, func() -> void:
			act.call()
			if visible:
				refresh())
		b.disabled = why != ""
		b.size_flags_vertical = SIZE_SHRINK_CENTER
		h.add_child(b)
	_body.add_child(p)

func _contracts() -> void:
	if missions.active:
		var m := missions.active
		_line(m.title, "En cours, vers %s." % missions.target_name, "Abandonner", missions.abandon)
	for m in missions.offers(landing):
		var note := m.brief + "\n"
		if m.kind == MissionSpec.Kind.RACE:
			note += "Prime au vainqueur : %s FC" % Game.fc(m.reward)
		else:
			note += "%s FC, %d min" % [Game.fc(m.reward), ceili(m.minutes)]
		_line(m.title, note, "Accepter" if m.kind != MissionSpec.Kind.RACE else "Prendre le départ", func() -> void:
			missions.take(m)
			closed.emit(), missions.can_take(m))

func _market() -> void:
	if not Game.catch.is_empty():
		if landing.buys_fish:
			var sum := 0
			for f: Array in Game.catch:
				sum += _fish_price(f)
			_line("Vendre toute la pêche", "%d poissons, %.1f kg" % [Game.catch.size(), Game.catch_kg()], "+%s FC" % Game.fc(sum), func() -> void:
				Game.catch.clear()
				Game.learn(8)
				Game.earn(sum, "Pêche vendue")
				Snd.say("marche_1", "Commerçante")
				missions.refresh_load())
		else:
			_line("Votre pêche", "%d poissons. Personne n'en achète ici." % Game.catch.size(), "", func() -> void: pass)
		for f: Array in Game.catch.slice(0, 8):
			var s := Game.fish_spec(f[0])
			_body.add_child(Look.label("%s (%s)   %.1f kg   %s FC" % [s.title, s.lingala, f[1], Game.fc(_fish_price(f))], 17, Look.DIM))
	var room := boat.spec.hold_kg - Game.goods_kg() - Game.catch_kg()
	if missions.active and missions.active.kind == MissionSpec.Kind.FREIGHT:
		room -= missions.active.amount
	_body.add_child(Look.label("Marchandises, par sac de 50 kg. Place en cale : %d sacs" % maxi(0, int(room / 50.0)), 17, Look.DIM))
	for g in Game.all_goods:
		var price := landing.price_of(g)
		var have: int = Game.goods.get(String(g.id), 0)
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Look.box(Color(1, 0.95, 0.82, 0.05), 3, 12))
		var h := Look.row(10)
		p.add_child(h)
		var v := Look.column(0)
		v.size_flags_horizontal = SIZE_EXPAND_FILL
		v.add_child(Look.label("%s (%s)" % [g.title, g.lingala], 20))
		v.add_child(Look.label("%s FC le sac%s" % [Game.fc(price), ", %d à bord" % have if have > 0 else ""], 16, Look.DIM))
		h.add_child(v)
		for n: int in [1, 5]:
			var b := Look.button("Acheter %d" % n, func() -> void:
				if Game.pay(price * n):
					Game.goods[String(g.id)] = have + n
					missions.refresh_load()
					refresh())
			b.disabled = room < n * 50.0 or Game.money < price * n
			h.add_child(b)
		var sell := Look.button("Vendre", func() -> void:
			Game.goods.erase(String(g.id))
			missions.refresh_load()
			Game.learn(have)
			Game.earn(int(price * 0.95) * have, g.title)
			refresh())
		sell.disabled = have == 0
		h.add_child(sell)
		_body.add_child(p)

func _fish_price(f: Array) -> int:
	return roundi(Game.fish_spec(f[0]).price_kg * f[1] * float(landing.prices.get("mbisi", 1.0)) / 100.0) * 100

func _workshop() -> void:
	const LITRE := 3400
	if not boat.spec.paddled:
		var need := boat.spec.tank - boat.fuel
		var cost := ceili(need * LITRE / 100.0) * 100
		var no := "" if landing.sells_fuel else "Pas d'essence ici"
		_line("Faire le plein", "%.0f litres sur %.0f. %s FC le litre." % [boat.fuel, boat.spec.tank, Game.fc(LITRE)], "%s FC" % Game.fc(cost), func() -> void:
			if Game.pay(cost): boat.fuel = boat.spec.tank, no if no != "" else ("Le réservoir est plein" if need < 0.5 else ("Pas assez d'argent" if Game.money < cost else "")))
		if need > 5.0 and landing.sells_fuel:
			_line("Cinq litres", "De quoi rejoindre le prochain débarcadère.", "%s FC" % Game.fc(LITRE * 5), func() -> void:
				if Game.pay(LITRE * 5): boat.fuel = minf(boat.spec.tank, boat.fuel + 5.0), "" if Game.money >= LITRE * 5 else "Pas assez d'argent")
	var fix := ceili((1.0 - boat.health) * maxf(boat.spec.price, 400000) * 0.05 / 500.0) * 500
	_line("Réparer la coque", "État : %d %%" % roundi(boat.health * 100), "%s FC" % Game.fc(fix), func() -> void:
		if Game.pay(fix): boat.health = 1.0, "Rien à réparer" if boat.health > 0.985 else ("Pas assez d'argent" if Game.money < fix else ""))
	if landing.has_garage:
		_body.add_child(Look.label("Peinture de la lisse, 12 000 FC", 17, Look.DIM))
		var grid := GridContainer.new()
		grid.columns = 3
		for n: String in PAINTS:
			var b := Look.button(n, func() -> void:
				if Game.pay(12000):
					boat.set_strake(PAINTS[n])
					Game.owned[Game.boat] = PAINTS[n].to_html()
					refresh())
			var s := Look.box(Color(1, 0.95, 0.82, 0.08), 3, 12, PAINTS[n], 10)
			b.add_theme_stylebox_override("normal", s)
			b.disabled = Game.money < 12000
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			grid.add_child(b)
		_body.add_child(grid)
	else:
		_body.add_child(Look.prose("La peinture et la vente de bateaux se font à Ngobila, à la Gombe, au Beach de Brazzaville et au Club nautique."))

func _fleet() -> void:
	for id: String in Game.boats:
		var s: BoatSpec = Game.boats[id]
		if s.price == 0 and not s.paddled:
			continue
		var facts := "%d km/h, %d places, %d kg" % [s.top_speed_kmh, s.seats, s.hold_kg]
		if id == Game.boat:
			_line(s.title, s.story + "\n" + facts, "", func() -> void: pass)
			(_body.get_child(-1).get_child(0) as HBoxContainer).add_child(Look.label("À quai", 18, Look.OCHRE, Look.STRONG))
		elif Game.owned.has(id):
			var away: bool = Game.hired.has(id)
			var no := "Terminez d'abord votre contrat" if missions.active else ("Trop petit pour ce que vous avez à bord" if Game.goods_kg() + Game.catch_kg() > s.hold_kg else "")
			_line(s.title, facts + ("\nConfié à un capita : il vous rapporte %s FC toutes les deux minutes." % Game.fc(int(s.price * 0.0022)) if away else ""), "Prendre la barre", func() -> void:
				Game.hired.erase(id)
				Game.boat = id
				boat_changed.emit(), no)
			if not away and s.price > 0:
				_line("Confier « %s » à un capita" % s.title, "Il transporte pour vous : %s FC toutes les deux minutes." % Game.fc(int(s.price * 0.0022)), "Confier", func() -> void: Game.hired.append(id))
		else:
			_line(s.title, s.story + "\n" + facts, "%s FC" % Game.fc(s.price), func() -> void:
				if Game.pay(s.price):
					Game.owned[id] = PAINTS["Bleu fleuve"].to_html()
					Game.toast.emit("%s est à vous" % s.title, 1), "" if Game.money >= s.price else "Il manque %s FC" % Game.fc(s.price - Game.money))
