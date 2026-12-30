@tool
extends Resource
class_name SnapPoint

## One place where a new piece can attach to an existing one.
## Position = host_anchor * host size + piece_anchor * new piece size + offset
## Anchors: 0 = center, 0.5 / -0.5 = that face. +X right, +Y up, +Z back.

## Which kind of piece can attach here.
@export var accepts : BuildPiece.Type = BuildPiece.Type.WALL
## The spot on the EXISTING piece.
@export var host_anchor : Vector3 = Vector3.ZERO
## Pushes the NEW piece out from that spot, by its own size.
@export var piece_anchor : Vector3 = Vector3.ZERO
## Extra nudge in meters.
@export var offset : Vector3 = Vector3.ZERO
@export_range(-180.0, 180.0, 1.0) var yaw_degrees : float = 0.0
## Copies this point to all 4 sides (for square pieces).
@export var all_four_sides : bool = false
## Turn the copies to face their side (walls). Off keeps them all facing the same way.
@export var turn_copies : bool = true

func get_transforms(host_size : Vector3, piece_size : Vector3) -> Array[Transform3D]:
	var local : Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_degrees)),
			host_anchor * host_size + piece_anchor * piece_size + offset)
	var out : Array[Transform3D] = []
	for i in (4 if all_four_sides else 1):
		var turn : Basis = Basis(Vector3.UP, i * PI * 0.5)
		out.append(Transform3D(turn * local.basis if turn_copies else local.basis, turn * local.origin))
	return out
