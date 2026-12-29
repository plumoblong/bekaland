extends Control
class_name UI

var _p : Player

@onready var alive : Control = get_node("Alive")
@onready var death : Control = get_node("Death")
@onready var respawn_label : Label = get_node("Death/Respawn")

@onready var water_overlay : TextureRect = get_node("WaterOverlay")
@onready var fire_overlay : AnimatedSprite2D = get_node("FireOverlay")
@onready var time_label : Label = get_node("Alive/Time")
@onready var interact_label: Label = get_node("Alive/Bars/InteractLabel")

@onready var crosshair : TextureRect = get_node("Alive/Crosshair")
@onready var placeable_icon : TextureRect = get_node("Alive/Crosshair/PlaceableIcon")
@onready var last_health_bar : ColorRect = get_node("Alive/Crosshair/LastHealth")

@onready var item_label : Label = get_node("Alive/Bars/ItemLabel")

@onready var _health_tooltip_rect : ColorRect = get_node("Alive/Bars/HealthTooltip")

var _last_health_alpha : float = 0.0
var _c_alpha : float
var _c_alpha2 : float
var _item_label_alpha : float = 0.0

const _HEART_AMOUNT : float = 10.0
const _HEART_STEP : float = 0.25
var ui_visible : bool = true

@onready var health_bar : TextureRect =  get_node("Alive/Bars/Health")
@onready var health_bar_bg : TextureRect = get_node("Alive/Bars/Health/Empty")
@onready var health_bar_heal : TextureRect = get_node("Alive/Bars/Health/Heal")

@onready var pulse_rect : ColorRect = get_node("Pulse")
var _pulse_tween : Tween

@onready var debug_label : Label = get_node("Debug")

var _health_tooltip : bool = false

func _ready() -> void:
	assert(get_parent() is Player)
	_p = get_parent()
	
	_health_tooltip_rect.mouse_entered.connect(_enable_health_tooltip)
	_health_tooltip_rect.mouse_exited.connect(_disable_health_tooltip)

func _physics_process(delta : float) -> void:
	if not _p or not _G.game: return
	
	if _p.health.alive:
		_update_alive(delta)
		alive.show()
		death.hide()
		alive.visible = not (_F.is_screenshoting and _F.get_config_entry("hide_ui_when_screenshot")) and ui_visible and _p.health.alive
	else:
		_update_dead()
		alive.hide()
		death.show()

	_update_debug()
	
	
func _update_alive(delta : float) -> void:
	_update_clock()
	_update_bars()
	_update_status()
	_update_last_health(delta)
	_update_item_label(delta)
	_handle_tooltip()
	placeable_icon.visible = _p.can_place_item()
	crosshair.modulate.a = (1.0 - _p.attacking.get_cooldown_progress() * 0.5) * 0.5
	if Input.is_action_just_pressed("hide_ui"):
		ui_visible = not ui_visible
	interact_label.visible = _p.can_interact and not _p.inv_manager.is_ui_open()

func _handle_tooltip() -> void:
	if _health_tooltip:
		_C.set_tooltip(str(int(_p.health.value * 100)) + "HP")

func _update_dead() -> void:
	respawn_label.text = "Respawning in " + str(ceili(_p.timer_respawn.time_left)) + " seconds."
	
func _update_status() -> void:
	water_overlay.visible = _p.status_effects.oxygen < 1.0 or _p.is_in_liquid()
	var a : float = (float(_p.is_submerged()) * 0.2) + (1.0 - _p.status_effects.oxygen) * 0.55
	var c : Color = Color("ff8a00") if _p.in_lava() else Color("0062ff")
	
	water_overlay.modulate = Color(c.r, c.g, c.b, a)
	
	fire_overlay.modulate.a = minf(_p.status_effects.burning, 1.0)
	fire_overlay.scale = get_viewport_rect().size / 32.0
	
func _update_bars() -> void:
	health_bar.size.x = 14.0 * (_p.health.get_ratio() * _HEART_AMOUNT)
	health_bar_bg.size.x = 14.0 * _HEART_AMOUNT
	health_bar_heal.size.x = 14.0 * (_p.health.get_heal_ratio() * _HEART_AMOUNT)
	
func _update_last_health(delta : float) -> void:
	if _last_health_alpha > 0.0:
		_last_health_alpha -= delta
		last_health_bar.visible = true
	else:
		last_health_bar.visible = false
		
func _update_item_label(delta : float) -> void:
	if _item_label_alpha > 0.0:
		_item_label_alpha -= delta * 0.8

	item_label.modulate.a = snappedf(min(1.0, _item_label_alpha), 0.15)

func set_last_health(health : float = 1.0) -> void:
	last_health_bar.anchor_left = 0.45
	last_health_bar.anchor_right = 0.45 + (health * 0.1)
	_last_health_alpha = 1.0
	$Alive/Crosshair/LastHealth/Label.text = str(health)

func set_item_label(text : String = "") -> void:
	item_label.text = text
	_item_label_alpha = 1.5

func _update_crosshair(delta : float) -> void:
	_c_alpha = float(_p.ray.is_colliding())
	_c_alpha2 = lerpf(_c_alpha2, _c_alpha, delta * 6.0)
	crosshair.modulate.a = 0.25 + (snappedf(_c_alpha2, 0.2) * 0.5)

func set_interact_text(text : String) -> void:
	interact_label.text = "Press F to " + text + "."

func _update_debug() -> void:
	if not OS.has_feature("debug"): return
	debug_label.visible = bool(_T.get_debug_value("info"))
	if debug_label.visible:
		debug_label.text = "pos " + str(_p.global_position) + "\n" + \
		"chunk pos" + str(_G.generation._player_chunk_pos) + " y: " + str(_p.global_position.y / _G.generation.get_dimension().terrain_max_height) + "\n\n" + \
		"base seed: " + str(_G.generation.get_dimension().base_noise.seed) + "\n" + \
		"high seed: " + str(_G.generation.get_dimension().high_noise.seed) + "\n" + \
		"low seed: " + str(_G.generation.get_dimension().low_noise.seed) + "\n" + \
		"select seed: " + str(_G.generation.get_dimension().select_noise.seed) + "\n" + \
		"temp seed: " + str(_G.generation.get_dimension().temperature_noise.seed) + "\n" + \
		"moisture seed: " + str(_G.generation.get_dimension().moisture_noise.seed) + "\n\n" + \
		"health: " + str(_p.health.value) + "\n" + \
		"oxygen: " + str(_p.status_effects.oxygen) + " burning: " + str(_p.status_effects.burning)

func _update_clock() -> void:
	var t : float = fposmod(_G.game.world_time + 0.25, 1.0)
	var total_minutes : int = roundi(t * 1440.0)
	
	var hours : int  = total_minutes / 60
	var minutes : int  = total_minutes % 60
	
	time_label.text = "%02d:%02d" % [hours, minutes]
	
	pulse_rect.color.a = snappedf(pulse_rect.color.a, 0.25)

func pulse(color : Color = Color(1.0, 0.32, 0.32, 0.71), time : float = 0.3) -> void:
	var end_color : Color = color * Color(1.0, 1.0, 1.0, 0.0)
	
	if _pulse_tween:
		_pulse_tween.kill()
	
	pulse_rect.color = color
	
	_pulse_tween = create_tween()
	_pulse_tween.tween_property(pulse_rect, "color", end_color, time).set_trans(Tween.TRANS_LINEAR)

func _disable_health_tooltip() -> void:
	print("no")
	_health_tooltip = false
	_C.set_tooltip("")
	
func _enable_health_tooltip() -> void:
	print("yes")
	_health_tooltip = true

func _get_inventory_string() -> String:
	var inv : Inventory = _p.inv_manager.inventory
	var s : String = "inv x" + str(inv.capacity) + "\n"
	
	for i : int in range(inv.slots.size()):
		var slot : InventorySlot = inv.slots[i]
		var d : String = "<empty>" if slot.is_empty() else "< " + slot.item.name + " x" + str(slot.quantity) + " >"
		s += d + "\n" if i % 5 == 0 else d
	
	return s
