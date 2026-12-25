extends Resource
class_name ChunkData

@export var version : int = 1

@export var foliage_types : PackedStringArray = PackedStringArray()
@export var foliage_type_index : PackedInt32Array = PackedInt32Array()
@export var foliage_position : PackedVector3Array = PackedVector3Array()
@export var foliage_yaw : PackedFloat32Array = PackedFloat32Array()

@export var placeable_ids : PackedInt32Array = PackedInt32Array()
@export var placeable_uids : PackedStringArray = PackedStringArray()
@export var placeable_position : PackedVector3Array = PackedVector3Array()
@export var placeable_rotation : PackedVector3Array = PackedVector3Array()
@export var placeable_extra : Array[Dictionary] = []

func add_foliage(type : String, pos : Vector3, yaw : float) -> void:
	var index : int = foliage_types.find(type)
	if index == -1:
		foliage_types.append(type)
		index = foliage_types.size() - 1
	foliage_type_index.append(index)
	foliage_position.append(pos)
	foliage_yaw.append(yaw)

func add_placeable(id : int, uid : String, pos : Vector3, rot : Vector3, extra : Dictionary) -> void:
	placeable_ids.append(id)
	placeable_uids.append(uid)
	placeable_position.append(pos)
	placeable_rotation.append(rot)
	placeable_extra.append(extra)

#detect changes in chunks
func signature() -> int:
	return hash([foliage_types, foliage_type_index, foliage_position, foliage_yaw,
			placeable_ids, placeable_uids, placeable_position, placeable_rotation, placeable_extra])
