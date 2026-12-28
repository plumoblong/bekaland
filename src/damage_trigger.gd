extends Area3D
class_name DamageTrigger

@export var damage : float = 0.05
@export var cooldown : float = 0.5

@export var player_only : bool = false
@export var npc_only : bool = false

func _on_body_entered(body : Node3D) -> void:
	if body.is_in_group(_G.GROUP_ENTITY):
		
		if body is Player:
			if npc_only:
				return
		else:
			if player_only:
				return
		
		body.health.hurt(damage)
		_restart(position.y)
		
func _restart(height : float) -> void:
	monitoring = false
	position.y = -400
	await get_tree().create_timer(cooldown).timeout
	monitoring = true
	position.y = height
