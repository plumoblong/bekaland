extends Area3D
class_name PlacementOverride

@export var override_type : String = "wall"
@export var shape : CollisionShape3D
@export var use_shape_override : bool = true
@export var offset_position : Vector3 = Vector3.ZERO
@export var offset_rotation : Vector3 = Vector3.ZERO

var used : bool = false

func _ready() -> void:
	add_to_group(_G.GROUP_CAN_PLACE)
	collision_layer = 1024
	collision_mask = 1024
	monitoring = false
	monitorable = false
	
## returns [position, rotation] in global space
func use() -> PackedVector3Array:
	var target : Node3D = shape if use_shape_override and shape else self
	# the offset turns with the target, so rotated walls snap correctly
	var t : Transform3D = target.global_transform.orthonormalized()
	return [t * offset_position, target.global_rotation + offset_rotation]

func disable() -> void:
	collision_layer = 1024
	collision_mask = 1024
	
func enable() -> void:
	collision_layer = 0
	collision_mask = 0
