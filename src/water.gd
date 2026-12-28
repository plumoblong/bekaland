extends Node3D
class_name Water

@export var mesh : MeshInstance3D
@export var area : Area3D
@export var shape : CollisionShape3D

const WATER_MAT : StandardMaterial3D = preload("res://material/water.tres")
const LAVA_MAT : StandardMaterial3D = preload("res://material/lava.tres")
const ICE_MAT : StandardMaterial3D = preload("res://material/ice.tres")

enum WaterType {
	WATER, LAVA, ICE
}

@export var current_type : WaterType = WaterType.WATER

func _ready() -> void:
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)

func _on_body_entered(body: Node3D) -> void:
	if body is not CharacterEntity or current_type == WaterType.ICE:
		return
	body.set_in_liquid(true, current_type == WaterType.LAVA)

func _on_body_exited(body: Node3D) -> void:
	if body is not CharacterEntity:
		return
	
	# still below sea level, so it only crossed into another chunk's water
	if body.global_position.y < _G.game.get_sea_level():
		return
	
	body.set_in_liquid(false)

func set_type(type : WaterType = WaterType.WATER) -> void:
	shape.disabled = type != WaterType.ICE
	current_type = type
	match type:
		WaterType.LAVA:
			mesh.material_override = LAVA_MAT
		WaterType.ICE:
			mesh.material_override = ICE_MAT
		_:
			mesh.material_override = WATER_MAT
