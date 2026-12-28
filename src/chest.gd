extends PlaceableContainer
class_name WoodenChest

@export var latch : Node3D

func _ready() -> void:
	setup_container()
	opened.connect(_opened)
	closed.connect(_closed)

func _opened() -> void:
	latch.rotation_degrees.x = -15.0
	await get_tree().create_timer(0.1).timeout
	latch.rotation_degrees.x = -45.0
	await get_tree().create_timer(0.1).timeout
	latch.rotation_degrees.x = -75.0
	
func _closed() -> void:
	latch.rotation_degrees.x = -45.0
	await get_tree().create_timer(0.1).timeout
	latch.rotation_degrees.x = -15.0
	await get_tree().create_timer(0.1).timeout
	latch.rotation_degrees.x = 0.0
