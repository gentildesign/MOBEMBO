extends Node
## The player's affairs: money, boats, catch, progress. Saved in user://mobembo.json.

signal changed
signal toast(text: String, tone: int)
signal said(who: String, lingala: String, french: String)

const FILE := "user://mobembo.json"
const RANKS: Array[String] = ["Moussaillon", "Piroguier", "Capita", "Capitaine du Pool", "Armateur", "Mokonzi ya Ebale"]
const RECORDS := {
	"course_pool": [["Mado Express", 243.0], ["Vieux Kasa", 256.5], ["Petit Jésus", 271.0], ["Trésor", 292.0]],
	"course_pirogues": [["Papa Ikolo", 329.0], ["Lisasi", 344.0], ["Mwana Mboka", 367.0]]}

var money := 60000
var xp := 0
var owned := {"pirogue": Color(0.1, 0.36, 0.62).to_html(), "pirogue_moteur": Color(0.72, 0.14, 0.10).to_html()}
## Boats left to a hired capita: they earn while the owner sails.
var hired: Array = []
var boat := "pirogue_moteur"
var fuel := {}
var health := {}
## Fish on board: [id, kilos].
var catch: Array = []
var goods := {}
var done: Array = []
var records := RECORDS.duplicate(true)
var world_days := 0.0
var last_landing := "ngobila"
var best_catch := {}
var settings := {"quality": 2, "volume": 0.9, "voices": 1.0, "music": 0.7, "fullscreen": false, "assist": true}
var boats := {}
var fish: Array[FishSpec] = []
var all_goods: Array[GoodSpec] = []
var missions: Array[MissionSpec] = []

func _ready() -> void:
	for f in _files("res://data/boats"): boats[String(f.id)] = f
	for f in _files("res://data/fish"): fish.append(f)
	for f in _files("res://data/goods"): all_goods.append(f)
	for f in _files("res://data/missions"): missions.append(f)
	read()

func _files(folder: String) -> Array[Resource]:
	var o: Array[Resource] = []
	for f in ResourceLoader.list_directory(folder):
		if f.ends_with(".tres"):
			o.append(load(folder + "/" + f))
	return o

func level() -> int:
	return 1 + int(sqrt(xp / 60.0))

func level_progress() -> float:
	var l := level() - 1
	return inverse_lerp(60.0 * l * l, 60.0 * (l + 1) * (l + 1), xp)

func rank() -> String:
	return RANKS[clampi((level() - 1) / 2, 0, RANKS.size() - 1)]

func earn(n: int, why := "") -> void:
	money += n
	changed.emit()
	if n > 0:
		Snd.play("gain", -8)
	if why != "":
		toast.emit("%s   %s%s FC" % [why, "+" if n >= 0 else "−", fc(absi(n))], 1 if n >= 0 else 0)

func learn(n: int) -> void:
	var l := level()
	xp += n
	if level() > l:
		toast.emit("Niveau %d — %s" % [level(), rank()], 1)
	changed.emit()

func pay(n: int) -> bool:
	if money < n:
		toast.emit("Il manque %s FC" % fc(n - money), 2)
		return false
	money -= n
	changed.emit()
	return true

static func fc(n: int) -> String:
	var s := str(absi(n))
	var o := ""
	while s.length() > 3:
		o = " " + s.right(3) + o
		s = s.left(-3)
	return ("-" if n < 0 else "") + s + o

func catch_kg() -> float:
	var k := 0.0
	for c: Array in catch:
		k += c[1]
	return k

func fish_spec(id: String) -> FishSpec:
	for f in fish:
		if String(f.id) == id:
			return f
	return null

func goods_kg() -> float:
	var k := 0.0
	for g: String in goods:
		k += goods[g] * 50.0
	return k

func record(race: String, time: float) -> int:
	var l: Array = records.get(race, [])
	l.append(["Vous", snappedf(time, 0.1)])
	l.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	var place := 0
	for i in l.size():
		if l[i][0] == "Vous" and is_equal_approx(l[i][1], snappedf(time, 0.1)):
			place = i + 1
			break
	# One line for the player: the best
	var seen := false
	var o := []
	for e: Array in l:
		if e[0] == "Vous":
			if seen: continue
			seen = true
		o.append(e)
	records[race] = o.slice(0, 8)
	return place

var _hire_clock := 0.0
func _process(dt: float) -> void:
	if hired.is_empty() or get_tree().paused:
		return
	_hire_clock += dt
	if _hire_clock > 120.0:
		_hire_clock = 0.0
		var sum := 0
		for id: String in hired:
			sum += int(boats[id].price * 0.0022)
		earn(sum, "Recette de vos capitas")

const KEPT := ["money", "xp", "owned", "hired", "boat", "fuel", "health", "catch", "goods", "done", "records", "world_days", "last_landing", "best_catch", "settings"]

func write() -> void:
	var d := {}
	for k: String in KEPT:
		d[k] = get(k)
	var f := FileAccess.open(FILE + ".tmp", FileAccess.WRITE)
	if not f:
		return
	f.store_string(JSON.stringify(d, "\t"))
	f.close()
	# A crash while writing never costs the old save
	DirAccess.rename_absolute(FILE + ".tmp", FILE)

func has_save() -> bool:
	return FileAccess.file_exists(FILE)

func read() -> void:
	if not has_save():
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if d is not Dictionary:
		return
	for k: String in KEPT:
		if not d.has(k):
			continue
		match typeof(get(k)):
			TYPE_INT: set(k, int(d[k]))
			TYPE_DICTIONARY:
				var o: Dictionary = get(k)
				if d[k] is Dictionary:
					for e: String in d[k]: o[e] = d[k][e]
			_: set(k, d[k])
	for g: String in goods:
		goods[g] = int(goods[g])
	settings.quality = int(settings.quality)

func restart() -> void:
	var keep := settings
	var fresh: Node = get_script().new()
	for k: String in KEPT:
		set(k, fresh.get(k))
	fresh.free()
	settings = keep
	changed.emit()
