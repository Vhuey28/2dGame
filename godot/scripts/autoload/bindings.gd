extends Node
## Runtime input map + rebinding, ported from my2Dgame/BindingManager.java.
## Bindings live in user://keybinds.cfg so they survive restarts.

signal bindings_changed

const CONFIG_PATH := "user://keybinds_v2.cfg"

const ACTIONS := [
	"move_up", "move_down", "move_left", "move_right",
	"melee", "dodge",
	"buy_troop", "troop_charge", "troop_defend", "troop_roam_toggle",
	"minimap_toggle", "archer_modifier", "pause",
	"interact", "switch_hero", "ability_1", "ability_2", "ability_3",
]

const DEFAULTS := {
	"move_up": KEY_W,
	"move_down": KEY_S,
	"move_left": KEY_A,
	"move_right": KEY_D,
	"melee": KEY_SPACE,
	"dodge": KEY_E,
	"buy_troop": KEY_B,
	"troop_charge": KEY_C,
	"troop_defend": KEY_V,
	"troop_roam_toggle": KEY_X,
	"minimap_toggle": KEY_M,
	"archer_modifier": KEY_SHIFT,
	"pause": KEY_P,
	"interact": KEY_F,
	"switch_hero": KEY_Q,
	"ability_1": KEY_1,
	"ability_2": KEY_2,
	"ability_3": KEY_3,
}

const LABELS := {
	"move_up": "Move Up", "move_down": "Move Down",
	"move_left": "Move Left", "move_right": "Move Right",
	"melee": "Attack", "dodge": "Dodge", "buy_troop": "Buy Troop",
	"troop_charge": "Charge", "troop_defend": "Defend",
	"troop_roam_toggle": "Roam", "minimap_toggle": "Minimap",
	"archer_modifier": "Archer Modifier", "pause": "Pause",
	"interact": "Interact", "switch_hero": "Switch Hero",
	"ability_1": "Hero Ability 1", "ability_2": "Hero Ability 2",
	"ability_3": "Hero Ability 3",
}

var keybinds: Dictionary = {}
var rebinding_action: String = ""


func _ready() -> void:
	_ensure_actions()
	load_bindings()
	apply_all()


func _ensure_actions() -> void:
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)


func apply_all() -> void:
	for action in ACTIONS:
		InputMap.action_erase_events(action)
		var code: int = int(keybinds.get(action, DEFAULTS[action]))
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		InputMap.action_add_event(action, ev)
	bindings_changed.emit()


func set_binding(action: String, keycode: int) -> void:
	if not ACTIONS.has(action):
		return
	# One key can only drive one action; steal it from the previous owner.
	for other in keybinds.keys():
		if other != action and int(keybinds[other]) == keycode:
			keybinds[other] = 0
			var still_bound := false
			for a in keybinds.keys():
				if a != other and int(keybinds[a]) == keycode:
					still_bound = true
			if not still_bound:
				pass
	keybinds[action] = keycode
	apply_all()
	save_bindings()


func action_for_key(keycode: int) -> String:
	for action in keybinds.keys():
		if int(keybinds[action]) == keycode:
			return action
	return ""


func key_label(action: String) -> String:
	var code: int = int(keybinds.get(action, DEFAULTS.get(action, 0)))
	if code == 0:
		return "Unbound"
	return OS.get_keycode_string(code)


func reset_defaults() -> void:
	keybinds.clear()
	for action in ACTIONS:
		keybinds[action] = DEFAULTS[action]
	apply_all()
	save_bindings()


func save_bindings() -> void:
	var cfg := ConfigFile.new()
	for action in keybinds.keys():
		cfg.set_value("keyboard", action, int(keybinds[action]))
	cfg.save(CONFIG_PATH)


func load_bindings() -> void:
	reset_without_saving()
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	for action in ACTIONS:
		if cfg.has_section_key("keyboard", action):
			keybinds[action] = int(cfg.get_value("keyboard", action))


func reset_without_saving() -> void:
	keybinds.clear()
	for action in ACTIONS:
		keybinds[action] = DEFAULTS[action]


func begin_rebind(action: String) -> void:
	rebinding_action = action


func _input(event: InputEvent) -> void:
	if rebinding_action.is_empty():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			rebinding_action = ""
			get_viewport().set_input_as_handled()
			return
		var code := int(event.physical_keycode if event.physical_keycode != 0 else event.keycode)
		var action := rebinding_action
		rebinding_action = ""
		set_binding(action, code)
		get_viewport().set_input_as_handled()
