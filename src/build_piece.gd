## Add as a child of a wall / floor / foundation scene to make other pieces snap to it.
extends Node
class_name BuildPiece

# add new kinds at the END, so the values already saved in your items don't shift
enum Type { NONE, FOUNDATION, WALL, FLOOR }

const GROUP : StringName = &"build_piece"

## What can snap to this piece, and where.
@export var snaps : SnapSet
## Width, height, depth. Match the Item's place_ghost_size.
@export var size : Vector3 = Vector3(4.0, 1.0, 4.0)

@onready var body : Node3D = get_parent()

func _ready() -> void:
	add_to_group(GROUP)

## World transforms where the CENTER of a new piece may go.
func get_sockets(new_type : Type, new_size : Vector3) -> Array[Transform3D]:
	var out : Array[Transform3D] = []
	if snaps == null:
		return out
	
	for point in snaps.points:
		if point and point.accepts == new_type:
			for local in point.get_transforms(size, new_size):
				out.append(body.global_transform * local)
	return out
