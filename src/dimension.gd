extends Resource
class_name Dimension

## One of these per dimension (island.tres, cave.tres, dream.tres).
## Order in Generation.dimensions must match Game.WorldType: ISLAND, CAVE, DREAM.

@export var display_name : String = "Island"

@export_group("Terrain")

@export_subgroup("Noisemaps")
@export var base_noise : FastNoiseLite
@export var high_noise : FastNoiseLite
@export var low_noise : FastNoiseLite
@export var select_noise : FastNoiseLite
@export var temperature_noise : FastNoiseLite
@export var moisture_noise : FastNoiseLite
@export var peaks_offset : float = -1.6
@export var land_offset : float = 0.0
@export var bumpiness : float = 0.06

@export_subgroup("Environment properties")
@export var terrain_max_height : float = 150.0
@export var biomes : Array[Biome]
@export var generate_ceiling : bool = false
@export var ceiling_level : float = 25.0

@export_group("Look")
@export var play_ambience : bool = false
@export var fog_min : float = 0.25
@export var fog_max : float = 1.0
@export var sea_level : float = 3.5
@export var has_water : bool = true
@export var water_is_lava : bool = false
@export var use_skybox : bool = true
## Leave empty to use the default sky gradient set on the Game node
@export var sky_gradient : Gradient
@export var minimal_light : float = 0.003

func randomize_noise_seed(rng : RandomNumberGenerator) -> void:
	base_noise.seed = rng.randi()
	high_noise.seed = rng.randi()
	low_noise.seed = rng.randi()
	select_noise.seed = rng.randi()
	temperature_noise.seed = rng.randi()
	moisture_noise.seed = rng.randi()
