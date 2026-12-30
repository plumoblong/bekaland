extends Resource
class_name Item

#enum ToolType {
#	NONE,
#	PICK,
#	AXE,
#	WEAPON,
#}

@export var name : String = "Dummy"
@export var icon : Texture2D = preload("res://texture/morph_0.png")

@export var max_stack : int = 99

@export_category("meta")
@export var emits_light : bool = false
@export var light_emit_color : Color = Color.WHITE

@export_category("placeable")

@export var placeable_id : Game.Placeables = Game.Placeables.NONE
## NONE = normal object (chest, furnace...). Anything else snaps.
@export var build_type : BuildPiece.Type = BuildPiece.Type.NONE
## Can't be placed on bare ground (walls, floors).
@export var requires_snap : bool = false
## How far R turns it while snapped. 180 for walls.
@export var snap_rotate_step : float = 90.0

@export var place_ghost_visible : bool = true
@export var place_ghost_size : Vector3 = Vector3.ONE
@export var place_ghost_offset : Vector3 = Vector3.ZERO 
@export var place_snap_to_normal : bool = false

@export_category("consumable")

@export var consumable : bool = false

@export var consumable_poison_chance : float = 0.0
@export var consumable_heal_value : float = 0.1
@export var consumable_heal_speed : float = 1.0

@export_category("tool info")

#@export var tool : ToolType = ToolType.NONE
@export var attack_type : Health.DamageType = Health.DamageType.GENERIC
@export var attack_knockback : float = 1.0
@export var attack_damage : float = 0.1
##multiplier
@export var wood_damage : float = 0.1
##multiplier
@export var rock_damage : float = 0.1
