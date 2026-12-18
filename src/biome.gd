extends Resource
class_name Biome

@export var biome_name : String = "Default"
@export var surface_color_gradient : Gradient

##Biome-only foliage
@export var foliage_rules : Array[FoliageRule]
##Biome-only structures
@export var structure_rules : Array[FoliageRule]
