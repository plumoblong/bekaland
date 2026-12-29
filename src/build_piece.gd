## Add as a child of a wall / floor / foundation scene to make other pieces snap to it.
extends Node
class_name BuildPiece

enum Type { NONE, FOUNDATION, WALL, FLOOR }

const GROUP : StringName = &"build_piece"
const SIDES : Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]

@export var type : Type = Type.FOUNDATION
## Width, height, depth. Match the Item's place_ghost_size.
@export var size : Vector3 = Vector3(4.0, 1.0, 4.0)

@onready var body : Node3D = get_parent()

func _ready() -> void:
	add_to_group(GROUP)

## World transforms where the CENTER of a new piece may go.
func get_sockets(new_type : Type, new_size : Vector3) -> Array[Transform3D]:
	var out : Array[Transform3D] = []
	var half : Vector3 = size * 0.5
	var new_half : Vector3 = new_size * 0.5
	
	if type == Type.WALL:
		if new_type == Type.WALL:
			# on top, left, right
			_add(out, Vector3(0.0, half.y + new_half.y, 0.0))
			_add(out, Vector3(half.x + new_half.x, new_half.y - half.y, 0.0))
			_add(out, Vector3(-half.x - new_half.x, new_half.y - half.y, 0.0))
		elif new_type == Type.FLOOR:
			# either side, flush with the top of the wall
			_add(out, Vector3(0.0, half.y - new_half.y, new_half.z))
			_add(out, Vector3(0.0, half.y - new_half.y, -new_half.z))
		return out
	
	# foundations and floors
	for side in SIDES:
		var edge : Vector3 = side * half
		edge.y = 0.0
		if new_type == Type.WALL:
			# standing on the edge, running along it
			_add(out, edge + Vector3.UP * (half.y + new_half.y), atan2(side.x, side.z))
		elif new_type == type:
			# neighbour with level tops
			_add(out, edge + side * new_half + Vector3.UP * (half.y - new_half.y))
	return out

func _add(out : Array[Transform3D], pos : Vector3, yaw : float = 0.0) -> void:
	out.append(body.global_transform * Transform3D(Basis(Vector3.UP, yaw), pos))
