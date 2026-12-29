@tool
class_name MissionSpec
extends Resource
## A contract. Copy a file of data/missions, change it in the inspector: it appears at its landing.
enum Kind { PASSENGERS, FREIGHT, RACE }
@export var id := &""
@export var title := ""
@export_multiline var brief := ""
@export var kind := Kind.PASSENGERS
## Landing ids.
@export var from_id := &""
@export var to_id := &""
## Passengers, or kilos.
@export var amount := 3
@export var cargo := ""
@export var reward := 30000
@export var xp := 40
## Minutes within which the full price is paid.
@export var minutes := 8.0
@export var level := 1
@export_group("Race")
## Buoys to pass, in metres on the river's plan (east, south).
@export var buoys := PackedVector2Array()
@export var boat_id := &""
@export var rivals := 3
