extends Resource
class_name Biome

@export var biome_name : String = "Default"
@export_range(0.0, 1.0) var temperature : float = 0.5
@export_range(0.0, 1.0) var moisture : float = 0.5
@export var surface_color_gradient : Gradient
@export var frozen_water : bool = false

##Biome-only foliage
@export var foliage_rules : Array[FoliageRule]
##Biome-only structures
@export var structure_rules : Array[StructureRule]
@export var animals : Dictionary[Spawner.NpcType, int] = {
	Spawner.NpcType.NONE : 10
}

@export var enemies : Dictionary[Spawner.NpcType, int] = {
	Spawner.NpcType.NONE : 10
}

func pick_animal() -> Spawner.NpcType:
	return Global.choose_from_chance(animals)

func pick_enemy() -> Spawner.NpcType:
	return Global.choose_from_chance(enemies)
