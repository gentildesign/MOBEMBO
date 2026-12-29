@tool
class_name Person
extends Node3D
## Somebody. Kinds come from assets/people; gestures are the animations they share.

const KINDS: Array[String] = ["pecheur", "piroguier", "docker", "sapeur", "maman", "commercante"]
static var _scenes := {}

@export_enum("pecheur", "piroguier", "docker", "sapeur", "maman", "commercante") var kind := "piroguier"
@export_enum("idle", "walk", "carry", "sit", "steer", "talk", "wave", "paddle", "cast", "haul", "work") var gesture := "idle"

var _anim: AnimationPlayer
var _path := PackedVector3Array()
var _pace := 1.15
var _leg := 0
var _load: Node3D

static func make(kind_: String, gesture_ := "idle") -> Person:
	var p := Person.new()
	p.kind = kind_
	p.gesture = gesture_
	return p

func _ready() -> void:
	if not _scenes.has(kind):
		_scenes[kind] = load("res://assets/people/%s.glb" % kind)
	var s: Node3D = _scenes[kind].instantiate()
	# glTF people look towards +Z; the game's forward is -Z
	s.rotation.y = PI
	add_child(s)
	_anim = s.find_child("AnimationPlayer", true, false)
	for n in _anim.get_animation_list():
		_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	for m: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_end = 420.0
		m.lod_bias = 0.7
		if m.mesh:
			for i in m.mesh.get_surface_count():
				var c := _dye(m.mesh.surface_get_material(i), randi() % 7)
				if c:
					m.set_surface_override_material(i, c)
	act(gesture)
	_anim.seek(randf() * 3.0, true)

## The same clothes in other colours, shared between all who wear them.
static var _dyes := {}
static func _dye(m: Material, n: int) -> Material:
	if n == 0 or not m is BaseMaterial3D or not (m.resource_name.begins_with("cloth") or m.resource_name.begins_with("pagne")):
		return null
	var k := "%d:%d" % [m.get_instance_id(), n]
	if not _dyes.has(k):
		var s := ShaderMaterial.new()
		s.shader = preload("res://src/people/cloth.gdshader")
		s.set_shader_parameter("cloth", m.albedo_texture)
		s.set_shader_parameter("tint", m.albedo_color)
		s.set_shader_parameter("weave", m.normal_texture)
		s.set_shader_parameter("turn", TAU * n / 7.0)
		_dyes[k] = s
	return _dyes[k]

func act(g: String, speed := 1.0) -> void:
	gesture = g
	if _anim and _anim.has_animation(g):
		_anim.play(g, 0.35, speed)

## Walks back and forth along a path (in the parent's frame). carrying: a load on the head on the way out.
func stroll(path: PackedVector3Array, carrying: Node3D = null) -> void:
	_path = path
	_load = carrying
	if carrying:
		carrying.position = Vector3(0, 1.80, 0)
		add_child(carrying)
	_leg = 0
	position = path[0]
	act("carry" if carrying else "walk")

var _wait := 0.0
func _physics_process(dt: float) -> void:
	if _path.is_empty() or Engine.is_editor_hint():
		return
	if _wait > 0.0:
		_wait -= dt
		if _wait <= 0.0:
			act("carry" if _load and _load.visible else "walk")
		return
	var goal := _path[_leg]
	var d := goal - position
	d.y = 0
	if d.length() < 0.12:
		if _leg == _path.size() - 1:
			_path.reverse()
			_leg = 0
			_wait = randf_range(1.5, 5.0)
			if _load:
				_load.visible = not _load.visible
			act("work" if _load else "talk")
		_leg += 1
		_leg = mini(_leg, _path.size() - 1)
		return
	var v := d.normalized() * _pace * dt
	position += v
	position.y = move_toward(position.y, goal.y, dt * 0.8) if d.length() < 3.0 else lerpf(position.y, goal.y, dt * 0.6)
	rotation.y = lerp_angle(rotation.y, atan2(-v.x, -v.z), dt * 6.0)
