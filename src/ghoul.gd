extends Enemy
class_name Ghoul

func _ready() -> void:
	enemy_setup()
	npc_damaged.connect(_damaged)

func _physics_process(delta: float) -> void:
	enemy_update(delta)

func _damaged(_value : float, _type : Health.DamageType) -> void:
	rotate_random()
