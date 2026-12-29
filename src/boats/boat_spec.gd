@tool
class_name BoatSpec
extends Resource
## Everything that makes one kind of craft different from another. Edit the .tres files of data/boats in the inspector.

@export var id := &""
@export var title := ""
@export_multiline var story := ""
## Name of the mesh in assets/models/boats.glb.
@export var mesh := ""
@export_group("Hull")
@export var length := 8.0
@export var beam := 1.0
## Height of the hull, keel to gunwale.
@export var height := 0.6
## Depth of the keel below the water, empty.
@export var draught := 0.2
@export var mass := 300.0
## Width of the stern compared with the beam: 0 pointed, 1 square.
@export_range(0, 1) var stern := 0.0
## Fullness of the bow: 2 sharp, 20 square.
@export var fullness := 3.0
@export_group("Drive")
## Moved with a paddle rather than an engine.
@export var paddled := false
@export var top_speed_kmh := 30.0
## Newtons at full throttle.
@export var thrust := 1500.0
## Largest angle of the engine or rudder, in degrees.
@export var helm_angle := 32.0
## Seconds from idle to full power.
@export var spool := 1.6
## Share of the hull that lifts out of the water at full speed.
@export_range(0, 1) var planing := 0.0
@export var tank := 25.0
## Litres an hour at full throttle.
@export var thirst := 14.0
## Mesh of a barge pushed ahead, if any.
@export var pushes := ""
@export var pushed_length := 0.0
@export_group("Trade")
@export var seats := 4
@export var hold_kg := 300.0
@export var price := 0
@export_group("Places")
## Where the pilot sits or stands (y at the feet or seat).
@export var pilot := Vector3(0, 0.3, 3)
@export var pilot_stands := false
@export var seat_places := PackedVector3Array()
@export var cargo_place := Vector3(0, 0.3, -1)
## Eye of the pilot for the inner view.
@export var eye := Vector3(0, 1.2, 2.4)
@export var camera_back := 11.0
@export_file("*.ogg") var engine_sound := "res://assets/audio/moteur_hb.ogg"
@export var engine_pitch := 1.0

func top_speed() -> float:
	return top_speed_kmh / 3.6
