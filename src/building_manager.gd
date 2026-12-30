## Moves the ghost, handles snapping, rotating, validity and placing.
extends Node
class_name BuildingManager

@export var snap_distance : float = 2.5
@export var free_rotate_step : float = 15.0
## Shrinks the overlap box so pieces that only touch don't block each other.
@export var overlap_margin : float = 0.3
@export_flags_3d_physics var overlap_mask : int = 0xFFFFFFFF

const COLOR_VALID : Color = Color(0.2, 1.0, 0.3, 0.4)
const COLOR_INVALID : Color = Color(1.0, 0.2, 0.2, 0.4)

var _ray : RayCast3D
var _ghost : MeshInstance3D
var _user : Node3D

var _valid : bool = false
var _rotation_steps : int = 0

func setup(user : Node3D, ray : RayCast3D, ghost : MeshInstance3D) -> void:
	_user = user
	_ray = ray
	_ghost = ghost
	hide_ghost()

func hide_ghost() -> void:
	_valid = false
	if _ghost:
		_ghost.hide()

## Call every physics frame while the player is in control.
func update(held : InventorySlot) -> void:
	if held == null or held.is_empty() or held.item.placeable_id == Game.Placeables.NONE:
		hide_ghost()
		return
	
	var item : Item = held.item
	
	if Input.is_action_just_pressed("rotate_place"):
		_rotation_steps += 1
	
	var hit : bool = _ray.is_colliding()
	var aim : Vector3 = _ray.get_collision_point() if hit else _ray.to_global(_ray.target_position)
	var free_position : Vector3 = aim + item.place_ghost_offset
	
	var target : Transform3D
	var snaps : Array[Transform3D] = _find_snaps(item, free_position)
	
	if not snaps.is_empty():
		# closest free socket, or the closest one shown red if all are taken
		target = _rotate_snapped(snaps[0], item)
		_valid = false
		for snap in snaps:
			var candidate : Transform3D = _rotate_snapped(snap, item)
			if not _is_blocked(candidate, item.place_ghost_size):
				target = candidate
				_valid = true
				break
	elif hit:
		target = Transform3D(_free_basis(item), free_position)
		_valid = not item.requires_snap and _is_buildable_surface() and not _is_blocked(_check_transform(target, item), item.place_ghost_size)
	else:
		hide_ghost()
		return
	
	_ghost.global_transform = Transform3D(target.basis * Basis.from_scale(item.place_ghost_size), target.origin)
	_ghost.mesh.material.albedo_color = COLOR_VALID if _valid else COLOR_INVALID
	_ghost.visible = item.place_ghost_visible

## Returns true if something was placed.
func try_place(held : InventorySlot) -> bool:
	if not _valid or held == null or held.is_empty():
		return false
	
	var before : int = held.quantity
	held.place_item(_ghost.global_position, _ghost.global_rotation)
	_valid = false
	# nothing is used up if the chunk there is not loaded
	return held.quantity < before

func _find_snaps(item : Item, near : Vector3) -> Array[Transform3D]:
	var found : Array[Transform3D] = []
	if item.build_type == BuildPiece.Type.NONE:
		return found
	
	for piece : BuildPiece in get_tree().get_nodes_in_group(BuildPiece.GROUP):
		# skip far away pieces (and ones in other, hidden dimensions)
		if not piece.body.is_visible_in_tree() or piece.body.global_position.distance_to(near) > 16.0:
			continue
		for socket in piece.get_sockets(item.build_type, item.place_ghost_size):
			if socket.origin.distance_to(near) <= snap_distance:
				found.append(socket)
	
	found.sort_custom(func(a : Transform3D, b : Transform3D) -> bool:
		return a.origin.distance_squared_to(near) < b.origin.distance_squared_to(near))
	return found

func _rotate_snapped(socket : Transform3D, item : Item) -> Transform3D:
	var step : float = deg_to_rad(item.snap_rotate_step)
	return Transform3D(socket.basis.rotated(socket.basis.y.normalized(), step * _rotation_steps), socket.origin)

func _free_basis(item : Item) -> Basis:
	var yaw : float = _user.global_rotation.y + deg_to_rad(free_rotate_step) * _rotation_steps
	var basis := Basis(Vector3.UP, yaw)
	if item.place_snap_to_normal:
		basis = Basis(Quaternion(Vector3.UP, _ray.get_collision_normal())) * basis
	return basis

func _is_buildable_surface() -> bool:
	var c : Node = _ray.get_collider() as Node
	if c == null:
		return false
	if c.is_in_group(_G.GROUP_CAN_PLACE):
		return true
	
	# the top of any floor or foundation counts too
	if _ray.get_collision_normal().y < 0.7:
		return false
	while c:
		if c.has_node("BuildPiece"):
			return true
		c = c.get_parent()
	return false

# Objects with their origin at the bottom would otherwise overlap the floor they stand on.
func _check_transform(target : Transform3D, item : Item) -> Transform3D:
	if item.build_type == BuildPiece.Type.NONE:
		target.origin.y += maxf(0.0, item.place_ghost_size.y * 0.5 - item.place_ghost_offset.y)
	return target

func _is_blocked(where : Transform3D, size : Vector3) -> bool:
	var box := BoxShape3D.new()
	box.size = (size - Vector3.ONE * overlap_margin).max(Vector3.ONE * 0.05)
	
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = where
	query.collision_mask = overlap_mask
	
	for result in _user.get_world_3d().direct_space_state.intersect_shape(query, 32):
		if _blocks(result.collider):
			return true
	return false

# Terrain is ignored on purpose so foundations can sink into slopes.
func _blocks(node : Node) -> bool:
	if node.is_in_group(_G.GROUP_ENTITY):
		return true
	while node:
		if node is Placeable or node.has_node("BuildPiece"):
			return true
		node = node.get_parent()
	return false
