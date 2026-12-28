extends Node
class_name CraftingManager


@export var inventory : Inventory
@export var crafting_ui : CraftingUI

var _current_stations : Array[CraftingRecipe.Station] = []
var _recipes : Array[CraftingRecipe]

const PATH : String = "res://data/item/recipes"

func _ready() -> void:
	refresh()

func refresh() -> void:
	_recipes = []
	for file : String in ResourceLoader.list_directory(PATH):
		var recipe : Resource = load(PATH.path_join(file)) as CraftingRecipe
		if recipe:
			if recipe.craftable:
				_T.echo("Added recipe " + file + " to CraftingManager")
				_recipes.append(recipe)

func get_aviable_recipes() -> Array[CraftingRecipe]:
	var a : Array[CraftingRecipe] = []
	
	for i : CraftingRecipe in _recipes: 
		if i.can_craft(inventory, _current_stations):
			a.append(i)
			
	return a

func set_inventory(inv : Inventory) -> void:
	inventory = inv

func add_station(station : CraftingRecipe.Station) -> void:
	if not (station in _current_stations): 
		_current_stations.append(station)

func remove_station(station : CraftingRecipe.Station) -> void:
	_current_stations = _current_stations.filter(func(s): return s != station)

func request_crafting_ui() -> void:
	crafting_ui.set_parameters(get_aviable_recipes(), inventory, _current_stations)
