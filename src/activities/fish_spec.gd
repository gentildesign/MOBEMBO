@tool
class_name FishSpec
extends Resource
## A fish of the Congo.
@export var id := &""
@export var title := ""
@export var lingala := ""
@export var latin := ""
@export var price_kg := 6000
@export var weight_min := 0.3
@export var weight_max := 2.0
@export var depth_min := 0.5
@export var depth_max := 10.0
## How common, compared with the others.
@export var common := 1.0
## 0 = taken with the net only, 1 = with the line only.
@export_range(0, 1) var line := 0.5
## Above 0: bites better at night.
@export_range(-1, 1) var night := 0.0
@export var fight := 0.4
