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
	#print(body)
	if body is not CharacterEntity:
		return
	body._is_in_water = current_type != WaterType.LAVA
	body._is_in_lava = current_type == WaterType.LAVA
	body.movement.movement_mult = 0.2 if current_type == WaterType.LAVA else 0.5
	
	if current_type == WaterType.LAVA:
		body.set_on_fire(1.0)
		
	elif current_type == WaterType.WATER:
		body.extinguish()
	 
func _on_body_exited(body: Node3D) -> void:
	#print(body)
	if body is not CharacterEntity:
		return
	
	if body.global_position.y < _G.game.get_sea_level():
		return
		
	body._is_in_water = false
	body._is_in_lava = false
	body.movement.movement_mult = 1.0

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
	
