extends Node3D

const CARD_SCENE_PRELOAD = preload("res://Card3D.tscn")
@export var CardScene: PackedScene = CARD_SCENE_PRELOAD

const BELEREN_FONT = preload("res://Beleren.ttf")
var MUSTICA_FONT: Font = ResourceLoader.load("res://MusticaPro-SemiBold.otf") if ResourceLoader.exists("res://MusticaPro-SemiBold.otf") else BELEREN_FONT
var ui_font_mode: String = "mustica"

func get_active_ui_font() -> Font:
	if ui_font_mode == "beleren":
		return BELEREN_FONT
	return MUSTICA_FONT if MUSTICA_FONT != null else BELEREN_FONT
const UI_BACKGROUND = Color(0.1, 0.1, 0.13, 0.9)
const UI_BORDER = Color(0.85, 0.7, 0.35, 0.8)

static var MANA_SYMBOL_REGEX: RegEx
static var MANA_COST_REGEX: RegEx
static var EQUIP_COST_REGEX: RegEx

@export_category("Hand Settings")
@export var hand_start_x: float = -2.0
@export var hand_y: float = -1.0
@export var hand_z: float = 6.0
@export var card_spacing_x: float = 0.8
@export var max_hand_width: float = 1.8

@export_category("Library Settings")
@export var library_x: float = -3.85
@export var library_y: float = 0.01
@export var library_z: float = 4.0
@export var card_thickness: float = 0.003

@export_category("Graveyard Settings")
@export var graveyard_x: float = -3.85
@export var graveyard_y: float = 0.01
@export var graveyard_z: float = 5.2

@export_category("Command Zone Settings")
@export var command_zone_x: float = -2.75
@export var command_zone_y: float = 0.01
@export var command_zone_z: float = 2.65

@export_category("Exile Settings")
@export var exile_x: float = -4.95
@export var exile_y: float = 0.01
@export var exile_z: float = 5.2

@export_category("Battlefield Lands Settings")
@export var battlefield_lands_start_x: float = -1.5
@export var battlefield_lands_y: float = 0.028
@export var battlefield_lands_z: float = 5.2
@export var battlefield_lands_spacing_x: float = 0.7

@export_category("Battlefield Non-Lands Settings")
@export var battlefield_non_lands_start_x: float = -1.5
@export var battlefield_non_lands_y: float = 0.028
@export var battlefield_non_lands_z: float = 4.0
@export var battlefield_non_lands_spacing_x: float = 0.7
@export var max_battlefield_width: float = 5.3
@export var max_stack_group_size: int = 5

const MANA_ICONS = {
	"W": "res://white.png",
	"U": "res://blue.png",
	"B": "res://black.png",
	"R": "res://red.png",
	"G": "res://green.png",
	"C": "res://colorless.png"
}

const COMMON_TOKENS = [
	{"name": "Treasure", "type_line": "Token Artifact — Treasure", "oracle_text": "{T}, Sacrifice this artifact: Add one mana of any color.", "query": "!" + "\"Treasure\" t:token -is:dfc"},
	{"name": "Clue", "type_line": "Token Artifact — Clue", "oracle_text": "{2}, Sacrifice this artifact: Draw a card.", "query": "!" + "\"Clue\" t:token -is:dfc"},
	{"name": "Food", "type_line": "Token Artifact — Food", "oracle_text": "{2}, {T}, Sacrifice this artifact: You gain 3 life.", "query": "!" + "\"Food\" t:token -is:dfc"},
	{"name": "Blood", "type_line": "Token Artifact — Blood", "oracle_text": "{1}, {T}, Discard a card, Sacrifice this artifact: Draw a card.", "query": "!" + "\"Blood\" t:token -is:dfc"},
	{"name": "Map", "type_line": "Token Artifact — Map", "oracle_text": "{1}, {T}, Sacrifice this artifact: Target creature you control explores.", "query": "!" + "\"Map\" t:token -is:dfc"},
	{"name": "Powerstone", "type_line": "Token Artifact — Powerstone", "oracle_text": "{T}: Add {C}. This mana can't be spent to cast a nonartifact spell.", "query": "!" + "\"Powerstone\" t:token -is:dfc"},
	{"name": "1/1 Soldier", "type_line": "Token Creature — Soldier", "power": "1", "toughness": "1", "oracle_text": "", "query": "t:soldier t:token pow=1 tou=1"},
	{"name": "1/1 Spirit", "type_line": "Token Creature — Spirit", "power": "1", "toughness": "1", "oracle_text": "Flying", "query": "t:spirit t:token pow=1 tou=1 o:flying"},
	{"name": "1/1 Goblin", "type_line": "Token Creature — Goblin", "power": "1", "toughness": "1", "oracle_text": "", "query": "t:goblin t:token pow=1 tou=1"},
	{"name": "2/2 Zombie", "type_line": "Token Creature — Zombie", "power": "2", "toughness": "2", "oracle_text": "", "query": "t:zombie t:token pow=2 tou=2"},
	{"name": "1/1 Saproling", "type_line": "Token Creature — Saproling", "power": "1", "toughness": "1", "oracle_text": "", "query": "t:saproling t:token pow=1 tou=1"},
	{"name": "1/1 Thopter", "type_line": "Token Artifact Creature — Thopter", "power": "1", "toughness": "1", "oracle_text": "Flying", "query": "t:thopter t:token pow=1 tou=1 o:flying"},
	{"name": "1/1 Servo", "type_line": "Token Artifact Creature — Servo", "power": "1", "toughness": "1", "oracle_text": "", "query": "t:servo t:token pow=1 tou=1"},
	{"name": "3/3 Beast", "type_line": "Token Creature — Beast", "power": "3", "toughness": "3", "oracle_text": "", "query": "t:beast t:token pow=3 tou=3"},
	{"name": "4/4 Angel", "type_line": "Token Creature — Angel", "power": "4", "toughness": "4", "oracle_text": "Flying, vigilance", "query": "t:angel t:token pow=4 tou=4 o:flying"},
	{"name": "4/4 Dragon", "type_line": "Token Creature — Dragon", "power": "4", "toughness": "4", "oracle_text": "Flying", "query": "t:dragon t:token pow=4 tou=4 o:flying"}
]

# Modular Managers
var event_ledger: GameEventLedger
var turn_manager: TurnManager
var combat_manager: CombatManager
var hud_manager: HUDManager
var zone_manager: ZoneManager
var deck_loader: DeckLoader
var ai_controller: AIController
var sound_manager: SoundManager
var network_manager: NetworkManager

# Engine State
var local_player_id: int = 1
var starting_player_id: int = 1
var player_life: Dictionary = {1: 40, 2: 40, 3: 40, 4: 40}
var player_display_names: Dictionary = {1: "Player 1", 2: "Player 2", 3: "Player 3", 4: "Player 4"}
var player_sleeves: Dictionary = {1: "", 2: "", 3: "", 4: ""}
var player_sleeve_textures: Dictionary = {}
const SLEEVES_SAVE_PATH = "user://player_sleeves.json"
var commander_damage: Dictionary = {1: {}, 2: {}, 3: {}, 4: {}}
var mana_pool: Dictionary = {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
var restricted_mana: Array[Dictionary] = []
var land_played_this_turn: bool = false
var game_started: bool = false
var mulligan_phase_active: bool = false
var touch_attack_mode: bool = false
var mulligan_count: int = 0
var mulligan_bottom_remaining: int = 0
var hovered_card: Node3D = null
var _last_upkeep_trigger_key: String = ""
var _last_draw_step_trigger_key: String = ""
var _last_combat_begin_trigger_key: String = ""
var _last_end_step_trigger_key: String = ""
var spells_cast_this_turn: int = 0
var last_turn_spells_cast: int = 0
var last_turn_max_player_spells: int = 0
var spells_cast_by_player_this_turn: Dictionary = {1: 0, 2: 0, 3: 0, 4: 0}
var draws_this_turn_by_player: Dictionary = {}
var draw_step_draws_this_turn_by_player: Dictionary = {}
var draws_by_player_this_turn: Dictionary = {1: 0, 2: 0, 3: 0, 4: 0}
var noncreature_spells_cast_by_player_this_turn: Dictionary = {1: 0, 2: 0, 3: 0, 4: 0}
var _counted_cast_spell_ids: Dictionary = {}
var delayed_spell_copy_triggers: Dictionary = {}
var delayed_end_step_triggers: Array[Dictionary] = []
var opponents_lost_life_this_turn: bool = false
var combat_damage_dealt_this_turn: Dictionary = {}
var undo_stack: Array[Dictionary] = []
const SAVE_GAME_PATH = "user://savegame.json"
var _legend_rule_pending: bool = false
var eliminated_players: Dictionary = {}
var drawn_from_empty_library: Dictionary = {1: false, 2: false, 3: false, 4: false}
var game_over_shown: bool = false
var player_counters: Dictionary = {1: {}, 2: {}, 3: {}, 4: {}}
var player_statuses: Dictionary = {1: [], 2: [], 3: [], 4: []}
var monarch_player_id: int = 0
var initiative_player_id: int = 0
var battlefield_day_night: String = ""
var player_dungeons: Dictionary = {1: {}, 2: {}, 3: {}, 4: {}}
@export var controller_cursor_speed: float = 950.0
var _popup_nav_cooldown: float = 0.0
var _virtual_cursor_pos: Vector2 = Vector2(-1.0, -1.0)
var _controller_cursor_canvas: CanvasLayer = null
var _controller_cursor_node: Control = null
var targeting_arcs_mesh: ImmediateMesh = null
var targeting_arcs_instance: MeshInstance3D = null

@onready var hand_container: Node3D = $Camera3D/HandContainer

var hand_cards: Array[Node3D] = []
var library_stack: Array[Node3D] = []
var graveyard_stack: Array[Node3D] = []
var exile_stack: Array[Node3D] = []
var battlefield_lands: Array[Node3D] = []
var battlefield_non_lands: Array[Node3D] = []
var command_zone_cards: Array[Node3D] = []
var commander_cast_counts: Dictionary = {}
var commander_mana_bonus_pool: Dictionary = {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
var last_mana_colors_spent: Array[String] = []
var last_phyrexian_life_paid: int = 0
var last_mana_spent_amount: int = 0
var paradigm_resolved_names: Dictionary = {}
var paradigm_spells_by_player: Dictionary = {}
var player_epic_locked: Dictionary = {}
var epic_spells_by_player: Dictionary = {}
var permanents_put_into_graveyard_this_turn: int = 0
var combat_damage_subtypes_by_player: Dictionary = {}
var combat_damage_assassin_or_cmdr: Dictionary = {}

func get_commander_color_identity(pid: int) -> Array[String]:
	var ci_set := {}
	var all_c: Array = command_zone_cards + battlefield_non_lands + battlefield_lands + graveyard_stack + exile_stack + hand_cards + library_stack
	if pid != local_player_id:
		all_c = (player_command_zones.get(pid, []) if "player_command_zones" in self else []) + battlefield_non_lands + battlefield_lands + player_graveyards.get(pid, []) + player_exile.get(pid, []) + player_hands.get(pid, []) + player_libraries.get(pid, [])
	for c in all_c:
		if not is_instance_valid(c): continue
		if c.has_meta("is_commander") and bool(c.get_meta("is_commander")) and get_card_owner_id(c) == pid:
			for ci in c.card_data.get("color_identity", []):
				ci_set[str(ci).to_upper()] = true
	var out: Array[String] = []
	for col_k in ["W", "U", "B", "R", "G"]:
		if ci_set.has(col_k): out.append(col_k)
	return out
var active_stack: Array = []

var central_stack_anchor: Node3D
var exile_anchor: Node3D
var library_anchor: Node3D
var graveyard_anchor: Node3D
var command_zone_anchor: Node3D

var stack_count_label: Label3D
var library_count_label: Label3D
var graveyard_count_label: Label3D
var commander_count_label: Label3D
var exile_count_label: Label3D

var player_stations: Dictionary = {}
var player_libraries: Dictionary = {}
var player_graveyards: Dictionary = {}
var player_exile: Dictionary = {}
var player_hands: Dictionary = {}
var player_command_zones: Dictionary = {}
var player_battlefield_lands: Dictionary = {}
var player_battlefield_non_lands: Dictionary = {}
var player_hand_containers: Dictionary = {}
var player_cameras: Dictionary = {}
var player_zone_labels: Dictionary = {}
var command_info_stations: Dictionary = {}

class StackObject extends RefCounted:
	var name: String = ""
	var effect_text: String = ""
	var source_card: Node3D = null
	var controller_id: int = 1
	var target_ref = null
	var target_requirement: String = ""
	var intervening_if_condition: String = "" 

func _ready() -> void:
	_initialize_regex_cache()

	event_ledger = GameEventLedger.new(); add_child(event_ledger)
	turn_manager = TurnManager.new(); add_child(turn_manager); turn_manager.setup(self)
	combat_manager = CombatManager.new(); add_child(combat_manager); combat_manager.setup(self)
	zone_manager = ZoneManager.new(); add_child(zone_manager); zone_manager.setup(self)
	hud_manager = HUDManager.new(); add_child(hud_manager); hud_manager.setup(self)
	deck_loader = DeckLoader.new(); add_child(deck_loader); deck_loader.setup(self)
	ai_controller = AIController.new(); add_child(ai_controller); ai_controller.setup(self)
	sound_manager = SoundManager.new(); add_child(sound_manager)
	network_manager = NetworkManager.new(); add_child(network_manager); network_manager.setup(self)
	if not child_exiting_tree.is_connected(_on_main_child_exiting_tree):
		child_exiting_tree.connect(_on_main_child_exiting_tree)
	network_manager.game_action_received.connect(_on_network_action_received)
	network_manager.match_start_received.connect(_on_network_match_start)

	setup_tabletop_layout()
	_load_table_settings()
	apply_playmat_theme(current_playmat_theme)
	_setup_room_environment()

	if OS.get_name() in ["Android", "iOS"]:
		Input.set_use_accumulated_input(true)
		Engine.max_fps = 60
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		if get_viewport():
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
			get_viewport().scaling_3d_scale = 0.85
	_load_player_sleeves()
	_load_player_playmats()
	_setup_zone_anchors()
	_setup_targeting_arcs()
	_setup_controller_cursor()
	EventBus.phase_changed.connect(_on_phase_changed_triggers)
	EventBus.combat_declared.connect(_on_combat_declared_triggers)
	EventBus.blocker_declared.connect(_on_blocker_declared_triggers)
	EventBus.damage_dealt.connect(_on_damage_dealt_triggers)
	EventBus.life_total_changed.connect(func(p, _n, delta):
		refresh_command_info_stations()
		if not suppress_combat_damage_popups and delta != 0: spawn_floating_3d_text(p, "%+d" % delta, Color(0.35, 0.95, 0.45) if delta > 0 else Color(1.0, 0.32, 0.32))
	)
	EventBus.damage_dealt.connect(func(s, t, amt):
		if amt > 0 and t is int:
			players_damaged_this_turn[int(t)] = true
		if amt > 0 and s is Node3D and is_instance_valid(s):
			record_match_stat(get_card_owner_id(s), "damage_dealt", amt)
		refresh_command_info_stations()
		if not suppress_combat_damage_popups and amt > 0 and (t is int or (t is Node3D and is_instance_valid(t))):
			spawn_floating_3d_text(t, "-%d" % amt, Color(1.0, 0.35, 0.25))
			if amt >= 3:
				var vfx_pos: Variant = _resolve_target_world_pos(t)
				if vfx_pos is Vector3:
					spawn_impact_vfx(vfx_pos, Color(1.0, 0.45, 0.15), 0.85)
	)
	EventBus.card_died.connect(func(c):
		if is_instance_valid(c):
			spawn_impact_vfx(c.global_position, Color(0.95, 0.25, 0.22), 1.0)
	)
	EventBus.card_entered_battlefield.connect(func(c, _z):
		if is_instance_valid(c) and c.has_meta("is_commander") and bool(c.get_meta("is_commander")):
			spawn_impact_vfx(c.global_position, Color(1.0, 0.84, 0.28), 1.35)
	)
	EventBus.turn_changed.connect(func(_pid, _t):
		opponents_lost_life_this_turn = false
		combat_damage_dealt_this_turn.clear()
		refresh_command_info_stations()
		refresh_playable_card_glows()
	)
	EventBus.phase_changed.connect(func(_p): refresh_playable_card_glows())
	EventBus.priority_changed.connect(func(_pid, _c): refresh_playable_card_glows())
	EventBus.mana_pool_changed.connect(func(_m): refresh_playable_card_glows())
	EventBus.stack_changed.connect(func(_s): refresh_playable_card_glows())
	EventBus.card_entered_battlefield.connect(func(_c, _z): refresh_playable_card_glows())
	EventBus.card_died.connect(func(_c): refresh_playable_card_glows())
	deck_loader.show_deck_selector_ui()

static func _initialize_regex_cache() -> void:
	if MANA_SYMBOL_REGEX == null:
		MANA_SYMBOL_REGEX = RegEx.new()
		MANA_SYMBOL_REGEX.compile("\\{([WUBRG2C])\\}")
	if MANA_COST_REGEX == null:
		MANA_COST_REGEX = RegEx.new()
		MANA_COST_REGEX.compile("\\{([^\\}]+)\\}")
	if EQUIP_COST_REGEX == null:
		EQUIP_COST_REGEX = RegEx.new()
		EQUIP_COST_REGEX.compile("Equip\\s*(\\{[^\\}]+\\}+)")

var _next_net_uid: int = 1000
var _trigger_fire_counts_this_turn: Dictionary = {}
var _trigger_last_turn: int = -1

func _instantiate_card() -> Node3D:
	var scene_to_spawn: PackedScene = CardScene if CardScene != null else CARD_SCENE_PRELOAD
	var c: Node3D = scene_to_spawn.instantiate()
	_next_net_uid += 1
	if "net_uid" in c: c.net_uid = _next_net_uid
	return c

func cache_custom_image_locally(src_path: String, prefix: String = "img") -> String:
	if src_path.is_empty() or src_path.begins_with("user://custom_cache/"):
		return src_path
	var img := Image.load_from_file(src_path)
	if img and not img.is_empty():
		DirAccess.make_dir_recursive_absolute("user://custom_cache")
		var out_path := "user://custom_cache/%s_%d.png" % [prefix, absi(src_path.hash())]
		if img.save_png(out_path) == OK:
			return out_path
	return src_path

func reset_game_and_reselect_decks() -> void:
	if hud_manager:
		hud_manager.hide_mulligan_ui()
		hud_manager.hide_card_preview()
	get_tree().reload_current_scene()


func set_inactive_players(inactive_pids: Array) -> void:
	for pid_v in inactive_pids:
		var pid := int(pid_v)
		eliminated_players[pid] = true
		player_life[pid] = 0
		if command_info_stations.has(pid):
			var r: Node3D = command_info_stations[pid].get("root", null)
			if is_instance_valid(r): r.visible = false
		if player_stations.has(pid):
			var st: Node3D = player_stations[pid].get("station", null)
			if is_instance_valid(st): st.visible = false

func is_player_eliminated(pid: int) -> bool:
	return bool(eliminated_players.get(pid, false))

func _eliminate_player(pid: int) -> void:
	eliminated_players[pid] = true
	if ai_controller and ai_controller.has_method("record_player_eliminated"):
		ai_controller.record_player_eliminated(pid, turn_manager.turn_number if turn_manager else 1)
	player_life[pid] = mini(0, int(player_life.get(pid, 0)))
	for perm in (battlefield_lands + battlefield_non_lands).duplicate():
		if is_instance_valid(perm) and get_card_owner_id(perm) == pid:
			zone_manager.remove_from_battlefield(perm)
			perm.visible = false
	for s_item in active_stack.duplicate():
		if s_item is Node3D and is_instance_valid(s_item) and get_card_owner_id(s_item) == pid:
			active_stack.erase(s_item)
			s_item.visible = false
		elif not (s_item is Node3D) and int(s_item.controller_id) == pid:
			active_stack.erase(s_item)
	zone_manager.update_battlefield_positions(true)
	refresh_command_info_stations()
	EventBus.notify_stack(active_stack.size())

	var alive: Array[int] = []
	for p in [1, 2, 3, 4]:
		if not is_player_eliminated(p): alive.append(p)
	if alive.size() <= 1 and not game_over_shown:
		game_over_shown = true
		var winner_pid: int = alive[0] if not alive.is_empty() else -1
		if ai_controller and ai_controller.has_method("record_game_outcome"):
			ai_controller.record_game_outcome(winner_pid)
		hud_manager.show_game_over_banner(winner_pid)

func modify_player_counter(pid: int, counter_name: String, delta: int) -> void:
	var key := counter_name.strip_edges().to_lower()
	if not player_counters.has(pid): player_counters[pid] = {}
	var next_val: int = maxi(0, int(player_counters[pid].get(key, 0)) + delta)
	if next_val == 0: player_counters[pid].erase(key)
	else: player_counters[pid][key] = next_val
	refresh_command_info_stations()
	run_state_based_actions()

func toggle_player_status(pid: int, status_name: String) -> void:
	if not player_statuses.has(pid): player_statuses[pid] = []
	var arr: Array = player_statuses[pid]
	if status_name in arr: arr.erase(status_name)
	else: arr.append(status_name)
	refresh_command_info_stations()
	if hud_manager: hud_manager.update_phase_ui()

func set_monarch(pid: int, from_network: bool = false) -> void:
	if not from_network and is_network_multiplayer():
		network_manager.dispatch_game_action("SET_MONARCH", {"pid": pid})
	monarch_player_id = pid
	refresh_command_info_stations()
	if hud_manager: hud_manager.update_phase_ui()

func set_initiative(pid: int, from_network: bool = false) -> void:
	if not from_network and is_network_multiplayer():
		network_manager.dispatch_game_action("SET_INITIATIVE", {"pid": pid})
	initiative_player_id = pid
	if pid > 0:
		advance_dungeon_for_player(pid, "Undercity")
	refresh_command_info_stations()
	if hud_manager: hud_manager.update_phase_ui()

func set_day_night(state_str: String, from_network: bool = false) -> void:
	if not from_network and is_network_multiplayer():
		network_manager.dispatch_game_action("SET_DAY_NIGHT", {"state": state_str})
	var changed := (battlefield_day_night != state_str)
	battlefield_day_night = state_str
	if changed and (state_str == "Day" or state_str == "Night"):
		var want_face := 1 if state_str == "Night" else 0
		for perm in battlefield_non_lands:
			if not is_instance_valid(perm): continue
			var ot_f0 := str(MagicRules.get_card_attribute(perm.card_data, "oracle_text", "", 0)).to_lower()
			if ("daybound" in ot_f0 or "nightbound" in ot_f0) and "active_face_index" in perm and int(perm.active_face_index) != want_face:
				if perm.has_method("transform_card"):
					perm.transform_card()
	refresh_command_info_stations()
	if hud_manager: hud_manager.update_phase_ui()
	if changed: run_state_based_actions()

func advance_dungeon_for_player(pid: int, dungeon_name: String = "Undercity") -> void:
	var cur_d: Dictionary = player_dungeons.get(pid, {})
	if cur_d.is_empty():
		set_player_dungeon(pid, dungeon_name, 1)
	else:
		var next_rm: int = int(cur_d.get("room", 1)) + 1
		if next_rm > 4:
			player_dungeons.erase(pid)
			refresh_command_info_stations()
		else:
			set_player_dungeon(pid, str(cur_d.get("name", dungeon_name)), next_rm)

func set_player_dungeon(pid: int, dungeon_name: String, room_num: int) -> void:
	if dungeon_name.is_empty():
		player_dungeons[pid] = {}
	else:
		player_dungeons[pid] = {"name": dungeon_name, "room": room_num}
	refresh_command_info_stations()

func get_player_display_name(pid: int) -> String:
	return str(player_display_names.get(pid, "Player %d" % pid))

const PLAYER_PLAYMATS_SAVE_PATH := "user://player_playmats.json"
var player_playmats: Dictionary = {}
var player_playmat_meshes: Dictionary = {}
var _default_player_playmat_tex: Texture2D = null
var _playmat_base_mesh: ArrayMesh = null
var _playmat_top_shader: Shader = null

func _get_rounded_playmat_base_mesh() -> ArrayMesh:
	if _playmat_base_mesh != null:
		return _playmat_base_mesh
	var hw := 3.1
	var hd := 1.725
	var r := 0.22
	var hy := 0.009
	var segs := 8
	var pts: Array[Vector2] = []
	var corners := [
		[Vector2(hw - r, -hd + r), -PI * 0.5, 0.0],
		[Vector2(hw - r, hd - r), 0.0, PI * 0.5],
		[Vector2(-hw + r, hd - r), PI * 0.5, PI],
		[Vector2(-hw + r, -hd + r), PI, PI * 1.5]
	]
	for c_info in corners:
		var cen: Vector2 = c_info[0]
		var a0: float = float(c_info[1])
		var a1: float = float(c_info[2])
		for s in range(segs + 1):
			var ang := lerpf(a0, a1, float(s) / float(segs))
			pts.append(cen + Vector2(cos(ang) * r, sin(ang) * r))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	for i in range(n):
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[(i + 1) % n]
		# Top cap triangle
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(0.0, hy, 0.0))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(p0.x, hy, p0.y))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(p1.x, hy, p1.y))
		# Side quad
		var d := (p1 - p0).normalized()
		var sn := Vector3(d.y, 0.0, -d.x)
		var t0 := Vector3(p0.x, hy, p0.y)
		var t1 := Vector3(p1.x, hy, p1.y)
		var b0 := Vector3(p0.x, -hy, p0.y)
		var b1 := Vector3(p1.x, -hy, p1.y)
		st.set_normal(sn); st.add_vertex(t0)
		st.set_normal(sn); st.add_vertex(b0)
		st.set_normal(sn); st.add_vertex(t1)
		st.set_normal(sn); st.add_vertex(t1)
		st.set_normal(sn); st.add_vertex(b0)
		st.set_normal(sn); st.add_vertex(b1)
	_playmat_base_mesh = st.commit()
	return _playmat_base_mesh

func _create_playmat_art_material(tex: Texture2D) -> ShaderMaterial:
	if _playmat_top_shader == null:
		_playmat_top_shader = Shader.new()
		_playmat_top_shader.code = """
shader_type spatial;
render_mode cull_back;
uniform sampler2D playmat_tex : source_color, filter_linear_mipmap;
uniform float aspect = 2.43137;
uniform float corner_radius = 0.08627;

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(aspect, 1.0);
	float d = sd_round_box(p, vec2(aspect * 0.5, 0.5), corner_radius);
	if (d > 0.0) {
		discard;
	}
	vec3 col = texture(playmat_tex, UV).rgb;
	// Outer neoprene edge binding
	if (d > -0.012) {
		col = mix(col, vec3(0.06, 0.07, 0.09), 0.78);
	}
	// Stitched thread seam just inside the binding
	if (d <= -0.012 && d >= -0.023) {
		float perim = (abs(p.x) + abs(p.y)) * 42.0;
		float dash = fract(perim);
		if (dash < 0.62) {
			col = mix(col, vec3(0.28, 0.26, 0.23), 0.50);
		} else {
			col *= 0.45;
		}
	}
	ALBEDO = col;
	ROUGHNESS = 0.78;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = _playmat_top_shader
	smat.set_shader_parameter("playmat_tex", tex)
	return smat

func _get_default_player_playmat_texture() -> Texture2D:
	if _default_player_playmat_tex != null:
		return _default_player_playmat_tex
	var w := 512
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new(); rng.seed = 108
	for y in range(h):
		for x in range(w):
			var nx := absf((float(x) / float(w)) * 2.0 - 1.0)
			var ny := absf((float(y) / float(h)) * 2.0 - 1.0)
			var edge := maxf(nx, ny)
			var grain := rng.randf_range(-0.015, 0.015)
			var base_r := 0.09 - edge * 0.03 + grain
			var base_g := 0.11 - edge * 0.03 + grain
			var base_b := 0.15 - edge * 0.03 + grain
			# Stitched gold double border
			var is_outer := (x >= 8 and x <= w - 9 and y >= 8 and y <= h - 9) and (x < 11 or x > w - 12 or y < 11 or y > h - 12)
			var is_inner := (x >= 16 and x <= w - 17 and y >= 16 and y <= h - 17) and (x < 18 or x > w - 19 or y < 18 or y > h - 19)
			if is_outer or is_inner:
				if ((x + y) % 6) < 4:
					img.set_pixel(x, y, Color(0.32, 0.29, 0.22, 1.0))
				else:
					img.set_pixel(x, y, Color(base_r, base_g, base_b, 1.0))
			else:
				# Subtle center ring emblem
				var dx := float(x) - float(w) * 0.5
				var dy := float(y) - float(h) * 0.5
				var rad := sqrt(dx * dx + dy * dy)
				if absf(rad - 54.0) < 1.6 or absf(rad - 42.0) < 1.1:
					img.set_pixel(x, y, Color(0.28, 0.25, 0.20, 1.0))
				else:
					img.set_pixel(x, y, Color(clampf(base_r, 0.0, 1.0), clampf(base_g, 0.0, 1.0), clampf(base_b, 0.0, 1.0), 1.0))
	_default_player_playmat_tex = ImageTexture.create_from_image(img)
	return _default_player_playmat_tex


const BUILTIN_SLEEVE_PRESETS := [
	{"id": "obsidian_gold", "name": "Obsidian & Gold", "c1": Color(0.08, 0.08, 0.11), "c2": Color(0.18, 0.14, 0.08), "acc": Color(0.92, 0.76, 0.32), "style": "compass"},
	{"id": "arcane_sapphire", "name": "Arcane Sapphire", "c1": Color(0.06, 0.12, 0.28), "c2": Color(0.12, 0.30, 0.62), "acc": Color(0.55, 0.86, 1.0), "style": "rings"},
	{"id": "crimson_ember", "name": "Crimson Ember", "c1": Color(0.14, 0.05, 0.06), "c2": Color(0.45, 0.10, 0.08), "acc": Color(1.0, 0.45, 0.18), "style": "slash"},
	{"id": "verdant_canopy", "name": "Verdant Canopy", "c1": Color(0.06, 0.16, 0.09), "c2": Color(0.14, 0.36, 0.18), "acc": Color(0.74, 0.90, 0.42), "style": "rings"},
	{"id": "ivory_onyx", "name": "Ivory & Onyx", "c1": Color(0.10, 0.10, 0.12), "c2": Color(0.86, 0.84, 0.78), "acc": Color(0.85, 0.70, 0.30), "style": "diamond"},
	{"id": "twilight_mist", "name": "Twilight Mist", "c1": Color(0.07, 0.08, 0.18), "c2": Color(0.10, 0.24, 0.34), "acc": Color(0.45, 0.78, 0.88), "style": "crescent"},
	{"id": "aether_storm", "name": "Aether Storm", "c1": Color(0.08, 0.12, 0.24), "c2": Color(0.28, 0.16, 0.42), "acc": Color(0.95, 0.62, 0.26), "style": "compass"},
	{"id": "shadowed_moss", "name": "Shadowed Moss", "c1": Color(0.07, 0.12, 0.09), "c2": Color(0.18, 0.10, 0.22), "acc": Color(0.52, 0.88, 0.45), "style": "hex"},
	{"id": "solar_legion", "name": "Solar Legion", "c1": Color(0.24, 0.10, 0.06), "c2": Color(0.58, 0.28, 0.10), "acc": Color(1.0, 0.88, 0.42), "style": "sun"},
	{"id": "biolum_reef", "name": "Bioluminescent Reef", "c1": Color(0.04, 0.16, 0.20), "c2": Color(0.08, 0.34, 0.38), "acc": Color(0.32, 0.96, 0.84), "style": "rings"},
	{"id": "astral_void", "name": "Astral Void", "c1": Color(0.06, 0.04, 0.12), "c2": Color(0.22, 0.08, 0.34), "acc": Color(0.86, 0.45, 1.0), "style": "hex"},
	{"id": "cathedral_glass", "name": "Cathedral Glass", "c1": Color(0.14, 0.10, 0.22), "c2": Color(0.12, 0.28, 0.38), "acc": Color(0.98, 0.78, 0.35), "style": "diamond"}
]

const BUILTIN_PLAYMAT_PRESETS := [
	{"id": "midnight_velvet", "name": "Midnight Velvet", "c1": Color(0.07, 0.10, 0.18), "c2": Color(0.13, 0.20, 0.34), "acc": Color(0.85, 0.72, 0.36), "style": "border"},
	{"id": "crimson_arena", "name": "Crimson Arena", "c1": Color(0.18, 0.06, 0.07), "c2": Color(0.36, 0.10, 0.10), "acc": Color(0.94, 0.56, 0.26), "style": "arena"},
	{"id": "emerald_glade", "name": "Emerald Glade", "c1": Color(0.06, 0.16, 0.10), "c2": Color(0.14, 0.32, 0.18), "acc": Color(0.68, 0.90, 0.45), "style": "mist"},
	{"id": "astral_nebula", "name": "Astral Nebula", "c1": Color(0.06, 0.05, 0.15), "c2": Color(0.24, 0.12, 0.40), "acc": Color(0.74, 0.54, 1.0), "style": "stars"},
	{"id": "desert_ruins", "name": "Desert Ruins", "c1": Color(0.26, 0.19, 0.12), "c2": Color(0.44, 0.32, 0.18), "acc": Color(0.92, 0.78, 0.42), "style": "border"},
	{"id": "obsidian_forge", "name": "Obsidian Forge", "c1": Color(0.08, 0.08, 0.10), "c2": Color(0.22, 0.10, 0.08), "acc": Color(1.0, 0.42, 0.14), "style": "arena"},
	{"id": "glacial_horizon", "name": "Glacial Horizon", "c1": Color(0.10, 0.18, 0.24), "c2": Color(0.24, 0.40, 0.48), "acc": Color(0.75, 0.95, 1.0), "style": "mist"},
	{"id": "royal_plum", "name": "Twilight Court", "c1": Color(0.14, 0.07, 0.18), "c2": Color(0.28, 0.14, 0.34), "acc": Color(0.84, 0.76, 0.96), "style": "border"},
	{"id": "ancient_scroll", "name": "Ancient Parchment", "c1": Color(0.32, 0.26, 0.18), "c2": Color(0.46, 0.38, 0.26), "acc": Color(0.24, 0.16, 0.10), "style": "arena"},
	{"id": "ocean_abyss", "name": "Oceanic Abyss", "c1": Color(0.04, 0.13, 0.22), "c2": Color(0.08, 0.28, 0.38), "acc": Color(0.38, 0.88, 0.96), "style": "mist"},
	{"id": "dusk_blossom", "name": "Dusk Blossom", "c1": Color(0.16, 0.11, 0.18), "c2": Color(0.32, 0.18, 0.28), "acc": Color(0.98, 0.68, 0.78), "style": "stars"},
	{"id": "cyber_grid", "name": "Cyber Grid", "c1": Color(0.06, 0.08, 0.11), "c2": Color(0.09, 0.16, 0.20), "acc": Color(0.24, 0.92, 0.82), "style": "grid"}
]

func _generate_cosmetic_image(kind: String, preset: Dictionary) -> Image:
	var w := 256 if kind == "sleeve" else 512
	var h := 356 if kind == "sleeve" else 288
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var c1: Color = preset["c1"]
	var c2: Color = preset["c2"]
	var acc: Color = preset["acc"]
	var style: String = str(preset.get("style", "border"))
	var cx := float(w) * 0.5
	var cy := float(h) * 0.5
	for y in range(h):
		var ny := float(y) / float(h)
		for x in range(w):
			var nx := float(x) / float(w)
			var dx := (float(x) - cx) / maxf(1.0, cx)
			var dy := (float(y) - cy) / maxf(1.0, cy)
			var r := sqrt(dx * dx + dy * dy)
			var base := c1.lerp(c2, clampf(1.0 - r * 0.82, 0.0, 1.0))
			var col := base
			var edge_x := minf(nx, 1.0 - nx)
			var edge_y := minf(ny, 1.0 - ny)
			var border_d := minf(edge_x, edge_y)
			if border_d < 0.025:
				col = base.darkened(0.45)
			elif absf(border_d - 0.042) < 0.005 or absf(border_d - 0.060) < 0.003:
				col = col.lerp(acc, 0.82)
			if kind == "sleeve":
				if style == "rings" and (absf(r - 0.42) < 0.022 or absf(r - 0.62) < 0.015):
					col = col.lerp(acc, 0.85)
				elif style == "diamond" and absf(absf(dx) + absf(dy) - 0.58) < 0.03:
					col = col.lerp(acc, 0.85)
				elif style == "compass" and (absf(dx) < 0.025 or absf(dy) < 0.025) and r < 0.62:
					col = col.lerp(acc, 0.78)
				elif style == "slash" and absf((nx - ny) * 0.9) < 0.045:
					col = col.lerp(acc, 0.80)
				elif style == "sun" and absf(sin(atan2(dy, dx) * 8.0)) > 0.92 and r > 0.20 and r < 0.72:
					col = col.lerp(acc, 0.72)
				elif style == "crescent" and r < 0.45 and sqrt((dx - 0.14) * (dx - 0.14) + dy * dy) > 0.36:
					col = col.lerp(acc, 0.82)
				elif style == "hex" and (int(floor((nx + ny) * 10.0)) % 2 == 0) and absf(r - 0.48) < 0.12:
					col = col.lerp(acc, 0.45)
				if r < 0.12:
					col = col.lerp(acc, 0.55 * (1.0 - r / 0.12))
			else:
				if style == "arena" and absf(r - 0.52) < 0.018:
					col = col.lerp(acc, 0.65)
				elif style == "grid" and (x % 32 < 2 or y % 32 < 2):
					col = col.lerp(acc, 0.35)
				elif style == "stars" and ((x * 73 + y * 151) % 397 == 0):
					col = acc
				elif style == "mist":
					var wave := 0.5 + 0.5 * sin(nx * 9.0 + sin(ny * 7.0) * 1.4)
					col = col.lerp(acc, 0.14 * wave)
			img.set_pixel(x, y, col)
	return img

func ensure_builtin_cosmetic_file(kind: String, preset: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute("user://builtin_cosmetics")
	var out_path := "user://builtin_cosmetics/%s_%s.png" % [kind, str(preset.get("id", "default"))]
	if not FileAccess.file_exists(out_path):
		var img := _generate_cosmetic_image(kind, preset)
		img.save_png(out_path)
	return out_path

func get_builtin_cosmetics_list(kind: String) -> Array[Dictionary]:
	var src := BUILTIN_SLEEVE_PRESETS if kind == "sleeve" else BUILTIN_PLAYMAT_PRESETS
	var out: Array[Dictionary] = []
	for p in src:
		out.append({"id": str(p["id"]), "name": str(p["name"]), "path": ensure_builtin_cosmetic_file(kind, p)})
	return out

func assign_random_ai_cosmetics(ai_pids: Array) -> void:
	var slvs := get_builtin_cosmetics_list("sleeve")
	var mats := get_builtin_cosmetics_list("playmat")
	slvs.shuffle()
	mats.shuffle()
	for i in range(ai_pids.size()):
		var pid := int(ai_pids[i])
		if not slvs.is_empty():
			set_player_sleeve(pid, str(slvs[i % slvs.size()]["path"]), false)
		if not mats.is_empty():
			set_player_playmat(pid, str(mats[i % mats.size()]["path"]), false)

func _load_player_playmats() -> void:
	if not FileAccess.file_exists(PLAYER_PLAYMATS_SAVE_PATH): return
	var f := FileAccess.open(PLAYER_PLAYMATS_SAVE_PATH, FileAccess.READ)
	if not f: return
	var json := JSON.new()
	if json.parse(f.get_as_text()) == OK and json.get_data() is Dictionary:
		var d: Dictionary = json.get_data()
		for k in d.keys():
			var pid := int(k)
			var p := str(d[k])
			if not p.is_empty() and FileAccess.file_exists(p):
				set_player_playmat(pid, p, false)

func _save_player_playmats() -> void:
	var f := FileAccess.open(PLAYER_PLAYMATS_SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(player_playmats))

func set_player_playmat(pid: int, file_path: String, save_to_disk: bool = true) -> void:
	var tex: Texture2D = null
	if file_path.is_empty() or not FileAccess.file_exists(file_path):
		player_playmats[pid] = ""
		tex = _get_default_player_playmat_texture()
	else:
		var img := Image.load_from_file(file_path)
		if img and not img.is_empty():
			if img.get_width() > 1024 or img.get_height() > 1024:
				img.resize(mini(img.get_width(), 1024), mini(img.get_height(), 1024), Image.INTERPOLATE_LANCZOS)
			tex = ImageTexture.create_from_image(img)
			player_playmats[pid] = file_path
		else:
			player_playmats[pid] = ""
			tex = _get_default_player_playmat_texture()
	if player_playmat_meshes.has(pid) and is_instance_valid(player_playmat_meshes[pid]):
		var mi: MeshInstance3D = player_playmat_meshes[pid]
		var top_art: MeshInstance3D = mi.get_node_or_null("TopArt")
		var target_mi: MeshInstance3D = top_art if top_art != null else mi
		target_mi.set_surface_override_material(0, _create_playmat_art_material(tex))
	if save_to_disk:
		_save_player_playmats()

func _load_player_sleeves() -> void:
	if not FileAccess.file_exists(SLEEVES_SAVE_PATH): return
	var f := FileAccess.open(SLEEVES_SAVE_PATH, FileAccess.READ)
	if not f: return
	var json := JSON.new()
	if json.parse(f.get_as_text()) == OK and json.get_data() is Dictionary:
		var d: Dictionary = json.get_data()
		for k in d.keys():
			var pid := int(k)
			var p := str(d[k])
			if not p.is_empty() and FileAccess.file_exists(p):
				set_player_sleeve(pid, p, false)

func _save_player_sleeves() -> void:
	var f := FileAccess.open(SLEEVES_SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(player_sleeves))

func get_player_sleeve_texture(pid: int) -> Texture2D:
	return player_sleeve_textures.get(pid, null)

func set_player_sleeve(pid: int, file_path: String, save_to_disk: bool = true) -> Texture2D:
	var tex: Texture2D = null
	if file_path.is_empty() or not FileAccess.file_exists(file_path):
		player_sleeves[pid] = ""
		player_sleeve_textures.erase(pid)
	else:
		var img := Image.load_from_file(file_path)
		if img and not img.is_empty():
			# Cap very large images while keeping stretchable UV aspect
			if img.get_width() > 1024 or img.get_height() > 1024:
				img.resize(mini(img.get_width(), 1024), mini(img.get_height(), 1024), Image.INTERPOLATE_LANCZOS)
			tex = ImageTexture.create_from_image(img)
			player_sleeves[pid] = file_path
			player_sleeve_textures[pid] = tex
		else:
			player_sleeves[pid] = ""
			player_sleeve_textures.erase(pid)
	if save_to_disk:
		_save_player_sleeves()
	return tex

func describe_target_for_log(tgt: Variant) -> String:
	if tgt == null: return ""
	if tgt is Array:
		var parts: Array[String] = []
		for el in tgt:
			var s := describe_target_for_log(el)
			if not s.is_empty(): parts.append(s)
		return ", ".join(parts)
	if tgt is int and int(tgt) > 0:
		var p_i := int(tgt)
		return "P%d (%s)" % [p_i, get_player_display_name(p_i)]
	if tgt is Node3D and is_instance_valid(tgt):
		var c_nm := str(tgt.card_data.get("name", "Permanent")) if "card_data" in tgt else "Permanent"
		var c_own := get_card_owner_id(tgt as Node3D)
		return "%s (P%d)" % [c_nm, c_own]
	return ""

func get_spell_effective_cmc(card_node: Node3D) -> int:
	if not is_instance_valid(card_node): return 0
	var base_cmc: int = int(card_node.card_data.get("cmc", 0))
	if card_node.has_meta("chosen_x"):
		var x_val := int(card_node.get_meta("chosen_x"))
		var mc := str(MagicRules.get_card_attribute(card_node.card_data, "mana_cost", ""))
		var x_count := mc.count("{X}")
		if x_count > 0:
			base_cmc += x_val * x_count
	return base_cmc

func get_card_owner_id(card_node: Node3D) -> int:
	if card_node and card_node.has_meta("owner_id"):
		return int(card_node.get_meta("owner_id"))
	return 1

func get_card_controller_id(card_node: Node3D) -> int:
	if not card_node or not is_instance_valid(card_node): return 1
	if card_node.is_on_battlefield:
		if card_node.has_meta("control_override_player_id"):
			return int(card_node.get_meta("control_override_player_id"))
		if "layer_controller_id" in card_node and int(card_node.layer_controller_id) > 0:
			return int(card_node.layer_controller_id)
	return get_card_owner_id(card_node)


func _setup_targeting_arcs() -> void:
	targeting_arcs_mesh = ImmediateMesh.new()
	targeting_arcs_instance = MeshInstance3D.new()
	targeting_arcs_instance.name = "TargetingArcs3D"
	targeting_arcs_instance.mesh = targeting_arcs_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	targeting_arcs_instance.material_override = mat
	add_child(targeting_arcs_instance)

func _process(delta: float) -> void:
	_update_controller_cursor(delta)
	_update_targeting_arcs()
	if _active_table_mat != null:
		_surface_anim_t += delta
		if current_playmat_theme == "ocean":
			_active_table_mat.uv1_offset = Vector3(sin(_surface_anim_t * 0.35) * 0.035, _surface_anim_t * 0.015, 0.0)
			_active_table_mat.roughness = 0.16 + 0.04 * sin(_surface_anim_t * 1.4)
		elif current_playmat_theme == "starfield":
			_active_table_mat.emission_enabled = true
			_active_table_mat.emission = Color(0.22, 0.30, 0.56)
			_active_table_mat.emission_energy_multiplier = 0.18 + 0.10 * sin(_surface_anim_t * 2.1)

func update_targeting_arcs() -> void:
	_update_targeting_arcs()

func _update_targeting_arcs() -> void:
	if not targeting_arcs_mesh: return
	var is_live_tgt: bool = hud_manager != null and hud_manager.active_target_callback.is_valid() and is_instance_valid(hud_manager.active_target_source) and is_instance_valid(hovered_card)
	var is_att_hover: bool = is_instance_valid(hovered_card) and ("attached_to" in hovered_card) and is_instance_valid(hovered_card.attached_to)
	var any_active: bool = (not active_stack.is_empty()) or is_live_tgt or is_att_hover
	if not any_active:
		for c in battlefield_non_lands:
			if is_instance_valid(c) and (bool(c.get("is_attacking")) or bool(c.get("is_blocking"))):
				any_active = true; break
	if not any_active:
		if _had_arcs_last_frame:
			targeting_arcs_mesh.clear_surfaces()
			_had_arcs_last_frame = false
		return
	_had_arcs_last_frame = true
	targeting_arcs_mesh.clear_surfaces()

	var arcs: Array = []

	# 1. Stack Spells & Abilities -> Targets
	for item in active_stack:
		var src_node: Node3D = null
		var tgt_val: Variant = null
		var eff_txt := ""
		if item is Node3D and is_instance_valid(item):
			src_node = item
			if item.has_meta("chosen_target"): tgt_val = item.get_meta("chosen_target")
			eff_txt = str(MagicRules.get_card_attribute(item.card_data, "oracle_text", "")).to_lower()
		else:
			src_node = item.source_card if is_instance_valid(item.source_card) else null
			tgt_val = item.target_ref
			eff_txt = str(item.effect_text).to_lower()

		if src_node and is_instance_valid(src_node) and tgt_val != null:
			var tgt_list: Array = tgt_val if tgt_val is Array else [tgt_val]
			for single_t in tgt_list:
				var end_pos: Variant = _resolve_target_world_pos(single_t)
				if end_pos is Vector3:
					var arc_col := Color(0.30, 0.88, 1.0, 0.95)
					if "damage" in eff_txt or "destroy" in eff_txt or "exile" in eff_txt or "sacrifice" in eff_txt or "counter target" in eff_txt or "-1/-1" in eff_txt or "loses " in eff_txt or "mill" in eff_txt:
						arc_col = Color(0.98, 0.22, 0.22, 0.95)
					elif "attach" in eff_txt or "equip" in eff_txt or "gain" in eff_txt or "+1/+1" in eff_txt or "untap" in eff_txt or "hexproof" in eff_txt or "indestructible" in eff_txt or "draw" in eff_txt:
						arc_col = Color(0.24, 0.92, 0.42, 0.95)
					var is_inspected: bool = (hud_manager != null and "inspected_stack_item" in hud_manager and hud_manager.inspected_stack_item == item)
					if is_inspected:
						arc_col = Color(1.0, 0.92, 0.30, 1.0)
					arcs.append({"start": src_node.global_position, "end": end_pos, "color": arc_col, "height": 1.15 if is_inspected else 0.9})

	if is_live_tgt and hovered_card != hud_manager.active_target_source:
		arcs.append({"start": hud_manager.active_target_source.global_position, "end": hovered_card.global_position, "color": Color(1.0, 0.88, 0.25, 0.98), "height": 1.05})
	if is_att_hover:
		arcs.append({"start": hovered_card.global_position, "end": hovered_card.attached_to.global_position, "color": Color(0.25, 0.92, 0.55, 0.92), "height": 0.65})

	# 2. Attacking & Blocking Creatures -> Combat Targets
	for card in battlefield_non_lands:
		if not is_instance_valid(card) or not card.is_on_battlefield: continue
		if bool(card.get("is_attacking")):
			var pw_tgt: Variant = card.get_meta("attacking_target_planeswalker") if card.has_meta("attacking_target_planeswalker") else (card.get_meta("attack_target_perm") if card.has_meta("attack_target_perm") else null)
			var end_pos: Variant = null
			if pw_tgt is Node3D and is_instance_valid(pw_tgt) and bool(pw_tgt.get("is_on_battlefield")):
				end_pos = _resolve_target_world_pos(pw_tgt)
			else:
				var pid: int = int(card.get("attacking_target_player_id"))
				end_pos = _resolve_target_world_pos(pid)
			if end_pos is Vector3:
				arcs.append({"start": card.global_position, "end": end_pos, "color": Color(1.0, 0.52, 0.10, 0.95), "height": 0.75}) # Orange: attacking
		if bool(card.get("is_blocking")) and card.get("blocking_target_creature") != null:
			var atk: Node3D = card.get("blocking_target_creature")
			if is_instance_valid(atk):
				arcs.append({"start": card.global_position, "end": atk.global_position, "color": Color(1.0, 0.88, 0.18, 0.95), "height": 0.55}) # Yellow: blocking

	if arcs.is_empty(): return

	targeting_arcs_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGMENTS := 28
	const RING_SIDES := 10
	const START_RADIUS := 0.068
	const END_RADIUS := 0.010
	var pulse_phase: float = float(Time.get_ticks_msec()) * 0.0045
	for arc in arcs:
		var p0: Vector3 = arc["start"] + Vector3(0.0, 0.06, 0.0)
		var p1: Vector3 = arc["end"] + Vector3(0.0, 0.06, 0.0)
		var col: Color = arc["color"]
		var h: float = arc["height"]
		var core_rings: Array[Array] = []
		var halo_rings: Array[Array] = []
		var core_cols: Array[Color] = []
		var halo_cols: Array[Color] = []
		for s in range(SEGMENTS + 1):
			var t := float(s) / float(SEGMENTS)
			var pos := p0.lerp(p1, t) + Vector3(0.0, sin(t * PI) * h, 0.0)
			var t_n := minf(1.0, t + 0.02)
			var t_p := maxf(0.0, t - 0.02)
			var pos_n := p0.lerp(p1, t_n) + Vector3(0.0, sin(t_n * PI) * h, 0.0)
			var pos_p := p0.lerp(p1, t_p) + Vector3(0.0, sin(t_p * PI) * h, 0.0)
			var fwd := (pos_n - pos_p)
			if fwd.length_squared() < 0.00001: fwd = Vector3.FORWARD
			fwd = fwd.normalized()
			var right := fwd.cross(Vector3.UP)
			if right.length_squared() < 0.001: right = fwd.cross(Vector3.RIGHT)
			right = right.normalized()
			var up_perp := right.cross(fwd).normalized()
			var wave := 0.5 + 0.5 * sin(t * TAU * 2.0 - pulse_phase)
			var edge_fade := smoothstep(0.0, 0.10, t) * smoothstep(1.0, 0.90, t)
			var base_rad := lerpf(START_RADIUS, END_RADIUS, t) * (1.0 + 0.18 * wave)
			var c_core := col.lightened(0.35 * wave)
			c_core.a = clampf(col.a * (0.68 + 0.28 * wave) * (0.35 + 0.65 * edge_fade), 0.05, 0.95)
			var c_halo := col.lightened(0.18 * wave)
			c_halo.a = clampf(col.a * (0.14 + 0.14 * wave) * edge_fade, 0.0, 0.30)
			core_cols.append(c_core)
			halo_cols.append(c_halo)
			var c_pts: Array[Vector3] = []
			var h_pts: Array[Vector3] = []
			for k in range(RING_SIDES):
				var ang := float(k) * TAU / float(RING_SIDES)
				var dir_v := right * cos(ang) + up_perp * sin(ang)
				c_pts.append(pos + dir_v * (base_rad * 0.62))
				h_pts.append(pos + dir_v * (base_rad * 1.55))
			core_rings.append(c_pts)
			halo_rings.append(h_pts)
		# Draw soft translucent outer halo first, then bright inner core with smooth per-vertex color interpolation
		for layer_i in range(2):
			var rings_arr: Array[Array] = halo_rings if layer_i == 0 else core_rings
			var cols_arr: Array[Color] = halo_cols if layer_i == 0 else core_cols
			for s in range(SEGMENTS):
				var r0: Array = rings_arr[s]
				var r1: Array = rings_arr[s + 1]
				var c0: Color = cols_arr[s]
				var c1: Color = cols_arr[s + 1]
				for k in range(RING_SIDES):
					var kn := (k + 1) % RING_SIDES
					targeting_arcs_mesh.surface_set_color(c0); targeting_arcs_mesh.surface_add_vertex(r0[k])
					targeting_arcs_mesh.surface_set_color(c0); targeting_arcs_mesh.surface_add_vertex(r0[kn])
					targeting_arcs_mesh.surface_set_color(c1); targeting_arcs_mesh.surface_add_vertex(r1[k])
					targeting_arcs_mesh.surface_set_color(c0); targeting_arcs_mesh.surface_add_vertex(r0[kn])
					targeting_arcs_mesh.surface_set_color(c1); targeting_arcs_mesh.surface_add_vertex(r1[kn])
					targeting_arcs_mesh.surface_set_color(c1); targeting_arcs_mesh.surface_add_vertex(r1[k])
	targeting_arcs_mesh.surface_end()

func _resolve_target_world_pos(target_val: Variant) -> Variant:
	if target_val is Node3D and is_instance_valid(target_val):
		return target_val.global_position
	elif target_val is int:
		var pid: int = int(target_val)
		if command_info_stations.has(pid):
			var cis_root: Node3D = command_info_stations[pid].get("root", null)
			if is_instance_valid(cis_root): return cis_root.global_position
		if player_stations.has(pid):
			var st: Node3D = player_stations[pid].get("non_lands_anchor", player_stations[pid].get("station", null))
			if is_instance_valid(st): return st.global_position
	return null

func counter_stack_item(index: int) -> void:
	if index < 0 or index >= active_stack.size(): return
	var item = active_stack[index]
	active_stack.remove_at(index)
	EventBus.notify_stack(active_stack.size())

	if item is Node3D and is_instance_valid(item):
		if item.has_method("set_highlight"): item.set_highlight(false)
		if item.has_meta("chosen_target"): item.remove_meta("chosen_target")
		zone_manager.move_to_graveyard(item)
	else:
		zone_manager.update_zone_counters()
	run_state_based_actions()

func _setup_zone_anchors() -> void:
	library_anchor = _create_anchor("LibraryAnchor", Vector3(library_x, library_y, library_z))
	graveyard_anchor = _create_anchor("GraveyardAnchor", Vector3(graveyard_x, graveyard_y, graveyard_z))
	command_zone_anchor = _create_anchor("CommandZoneAnchor", Vector3(command_zone_x, command_zone_y, command_zone_z))
	exile_anchor = _create_anchor("ExileAnchor", Vector3(exile_x, exile_y, exile_z))

	library_count_label = _create_3d_label("LibraryCountLabel", library_anchor, Color(1, 0.9, 0.6, 1))
	graveyard_count_label = _create_3d_label("GraveyardCountLabel", graveyard_anchor, Color(1, 1, 1, 1))
	commander_count_label = _create_3d_label("CommanderTaxCountLabel", command_zone_anchor, Color(1, 0.85, 0.4, 1))
	exile_count_label = _create_3d_label("ExileCountLabel", exile_anchor, Color(0.7, 0.7, 0.8, 1))
	_create_zone_click_area(graveyard_anchor, local_player_id, "graveyard")
	_create_zone_click_area(exile_anchor, local_player_id, "exile")
	stack_count_label = _create_3d_label("StackCountLabel", central_stack_anchor, Color(0.9, 0.4, 0.4, 1), Vector3(-1.0, 0.4, 0.0))


func _create_zone_click_area(anchor: Node3D, pid: int, zone_kind: String) -> void:
	var area := Area3D.new()
	area.name = "%s_ClickArea_%d" % [zone_kind.capitalize(), pid]
	area.input_ray_pickable = true
	area.set_meta("zone_pid", pid)
	area.set_meta("zone_kind", zone_kind)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.75, 0.35, 1.0)
	col.shape = box
	col.position = Vector3(0, 0.15, 0)
	area.add_child(col)
	anchor.add_child(area)
	area.input_event.connect(func(_cam, event, _pos, _norm, _shape):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if zone_kind == "graveyard":
				var cards: Array = graveyard_stack if pid == local_player_id else player_graveyards.get(pid, [])
				hud_manager.open_zone_viewer("%s's Graveyard" % get_player_display_name(pid), cards, pid)
			else:
				var cards: Array = exile_stack if pid == local_player_id else player_exile.get(pid, [])
				hud_manager.open_zone_viewer("%s's Exile" % get_player_display_name(pid), cards, pid)
	)

func cast_from_graveyard(card_node: Node3D, mode: String, alt_cost: String, exile_other_count: int) -> void:
	if not turn_manager.holds_priority(local_player_id): return
	var gy_face_idx: int = 1 if (mode == "aftermath" and MagicRules.has_multiple_faces(card_node.card_data)) else 0
	var is_instant := MagicRules.can_cast_at_instant_speed(card_node.card_data, gy_face_idx, local_player_id, self)
	if mode == "unearth" or not is_instant:
		if not turn_manager.can_act_sorcery_speed(local_player_id): return

	if mode == "escape":
		if graveyard_stack.size() - 1 < exile_other_count: return

	var finalize_gy = func(chosen_tgt: Variant):
		if not can_pay_and_drain_cost(alt_cost): return
		if mode == "escape":
			var exiled := 0
			for c in graveyard_stack.duplicate():
				if c == card_node: continue
				graveyard_stack.erase(c)
				zone_manager.move_to_exile(c)
				exiled += 1
				if exiled >= exile_other_count: break

		graveyard_stack.erase(card_node)
		if mode == "scavenge":
			zone_manager.move_to_exile(card_node)
			if chosen_tgt is Node3D and is_instance_valid(chosen_tgt) and chosen_tgt.has_method("modify_counters"):
				chosen_tgt.modify_counters(maxi(1, MagicRules.get_base_power(card_node.card_data, 0)))
			zone_manager.update_zone_counters()
			return
		if mode == "embalm" or mode == "eternalize" or mode == "encore":
			zone_manager.move_to_exile(card_node)
			var tok_d: Dictionary = card_node.card_data.duplicate(true)
			if mode == "eternalize":
				tok_d["power"] = "4"; tok_d["toughness"] = "4"; tok_d["colors"] = ["B"]
			elif mode == "embalm":
				tok_d["colors"] = ["W"]
			_spawn_new_token(tok_d, 1, local_player_id)
			zone_manager.update_zone_counters()
			return
		if mode == "disturb" and MagicRules.has_multiple_faces(card_node.card_data):
			card_node.active_face_index = 1
		if mode == "unearth":
			card_node.set_meta("unearthed", true)
			card_node.grant_layer_keyword("haste")
			card_node.has_summoning_sickness = false
			var gt := card_node.global_transform
			card_node.reparent(self, true)
			card_node.global_transform = gt
			card_node.is_on_battlefield = true
			battlefield_non_lands.append(card_node)
			EventBus.notify_etb(card_node, "Graveyard")
			check_and_queue_triggers("ETB", card_node)
			zone_manager.update_battlefield_positions(true)
			zone_manager.update_zone_counters()
			run_state_based_actions()
		else:
			if mode == "aftermath" and MagicRules.has_multiple_faces(card_node.card_data):
				card_node.active_face_index = 1
				card_node.set_meta("cast_via_flashback", true)
			if mode == "beam me up":
				for cr_b in battlefield_non_lands:
					if is_instance_valid(cr_b) and cr_b.is_on_battlefield and get_card_controller_id(cr_b) == local_player_id and MagicRules.is_creature(cr_b.card_data, 0, cr_b):
						zone_manager.move_to_hand(cr_b)
						break
				card_node.set_meta("cast_via_flashback", true)
			if mode == "flashback": card_node.set_meta("cast_via_flashback", true)
			if chosen_tgt != null: card_node.set_meta("chosen_target", chosen_tgt)
			zone_manager.move_to_stack(card_node)
			zone_manager.update_zone_counters()

	var oracle_lower: String = str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", gy_face_idx)).to_lower()
	if mode == "scavenge":
		hud_manager.start_generic_targeting("SCAVENGE — TARGET CREATURE", func(tgt): finalize_gy.call(tgt), "creature", card_node)
	elif mode != "unearth" and mode != "embalm" and mode != "eternalize" and mode != "encore" and "target" in oracle_lower:
		var req := OracleParser.extract_target_requirement(oracle_lower)
		hud_manager.start_generic_targeting("SELECT TARGET FOR %s" % str(card_node.card_data.get("name", "SPELL")), func(tgt):
			card_node.set_meta("target_requirement", req)
			finalize_gy.call(tgt)
		, req, card_node)
	else:
		finalize_gy.call(null)

func _create_anchor(node_name: String, pos: Vector3) -> Node3D:
	var anchor := Node3D.new()
	anchor.name = node_name
	anchor.position = pos
	add_child(anchor)
	return anchor

func _create_anchor_child(node_name: String, pos: Vector3, parent: Node) -> Node3D:
	var anchor := Node3D.new()
	anchor.name = node_name
	anchor.position = pos
	parent.add_child(anchor)
	return anchor

static var _zone_bezier_mat: ShaderMaterial = null

func _get_zone_bezier_mat() -> ShaderMaterial:
	if _zone_bezier_mat != null:
		return _zone_bezier_mat
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	float d = clamp(abs(UV.x - 0.5) * 2.0, 0.0, 1.0);
	float bez = 1.0 - (d * d * (3.0 - 2.0 * d));
	float v_f = smoothstep(0.0, 0.22, UV.y) * smoothstep(1.0, 0.78, UV.y);
	ALBEDO = vec3(0.04, 0.07, 0.14);
	ALPHA = pow(bez, 1.25) * v_f * 0.90;
}"""
	_zone_bezier_mat = ShaderMaterial.new()
	_zone_bezier_mat.shader = sh
	_zone_bezier_mat.render_priority = -1
	return _zone_bezier_mat

func _create_3d_label(label_name: String, parent_node: Node3D, modulate_color: Color, offset := Vector3(0.0, 0.4, 0.0)) -> Label3D:
	var lbl := Label3D.new()
	if BELEREN_FONT: lbl.font = BELEREN_FONT
	lbl.name = label_name
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 48
	lbl.pixel_size = 0.003
	lbl.modulate = modulate_color
	lbl.position = offset
	parent_node.add_child(lbl)
	MagicRules.apply_label3d_shadow(lbl, Vector3(0.014, -0.016, -0.002), 0.80)
	var bd := MeshInstance3D.new()
	bd.name = "BezierBackdrop"
	var qm := QuadMesh.new()
	qm.size = Vector2(0.32, 0.13)
	bd.mesh = qm
	bd.material_override = _get_zone_bezier_mat()
	bd.position = Vector3(0.0, 0.0, -0.006)
	bd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lbl.add_child(bd)
	return lbl

func _setup_command_info_stations() -> void:
	var station_cfgs := [
		{"id": 1, "pos": Vector3(0.0, 0.025, 1.05), "rot_y": 0.0},
		{"id": 2, "pos": Vector3(-1.15, 0.025, 0.0), "rot_y": -PI / 2.0},
		{"id": 3, "pos": Vector3(0.0, 0.025, -1.05), "rot_y": PI},
		{"id": 4, "pos": Vector3(1.15, 0.025, 0.0), "rot_y": PI / 2.0}
	]
	for sc in station_cfgs:
		var pid: int = sc["id"]
		var root := Node3D.new()
		root.name = "CommandInfoStation_%d" % pid
		root.position = sc["pos"]
		root.rotation.y = sc["rot_y"]
		add_child(root)

		# Gold trim frame matching UI_BORDER
		var border_mesh := MeshInstance3D.new()
		var b_box := BoxMesh.new()
		b_box.size = Vector3(1.26, 0.014, 0.56)
		border_mesh.mesh = b_box
		var b_mat := StandardMaterial3D.new()
		b_mat.albedo_color = UI_BORDER
		b_mat.metallic = 0.35
		b_mat.roughness = 0.4
		border_mesh.material_override = b_mat
		root.add_child(border_mesh)

		# Dark slate inner plate matching UI_BACKGROUND
		var bg_mesh := MeshInstance3D.new()
		var bg_box := BoxMesh.new()
		bg_box.size = Vector3(1.20, 0.018, 0.50)
		bg_mesh.mesh = bg_box
		var bg_mat := StandardMaterial3D.new()
		bg_mat.albedo_color = Color(UI_BACKGROUND.r, UI_BACKGROUND.g, UI_BACKGROUND.b, 1.0)
		bg_mat.roughness = 0.7
		bg_mesh.material_override = bg_mat
		root.add_child(bg_mesh)

		var hover_area := Area3D.new()
		hover_area.name = "StationHoverArea_%d" % pid
		hover_area.input_ray_pickable = true
		hover_area.set_meta("station_pid", pid)
		var h_col := CollisionShape3D.new()
		var h_box := BoxShape3D.new()
		h_box.size = Vector3(1.30, 0.16, 0.60)
		h_col.shape = h_box
		hover_area.add_child(h_col)
		root.add_child(hover_area)
		var pid_cap := pid
		hover_area.mouse_entered.connect(func():
			if hud_manager and hud_manager.has_method("show_player_station_preview"):
				hud_manager.show_player_station_preview(pid_cap)
		)
		hover_area.mouse_exited.connect(func():
			if hud_manager and hud_manager.has_method("hide_player_station_preview"):
				hud_manager.hide_player_station_preview()
		)
		hover_area.input_event.connect(func(_cam, event, _pos, _norm, _shape):
			var is_tap: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.device != -1) or (event is InputEventScreenTouch and event.pressed)
			if not is_tap: return
			if hud_manager and hud_manager.active_target_callback.is_valid():
				if not is_player_eliminated(pid_cap):
					hud_manager.select_target(pid_cap)
				return
			if turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS and turn_manager.is_local_player_turn():
				if combat_manager and combat_manager.pending_attacker != null and pid_cap != local_player_id:
					if combat_manager.assign_attacker_target(combat_manager.pending_attacker, pid_cap):
						if hud_manager: hud_manager.show_toast("Attacking %s" % get_player_display_name(pid_cap), Color(0.95, 0.78, 0.35, 1.0))
						sync_network_state()
		)

		var name_lbl := Label3D.new()
		if BELEREN_FONT: name_lbl.font = BELEREN_FONT
		MagicRules.sync_label3d_shadow(name_lbl, get_player_display_name(pid))
		name_lbl.position = Vector3(0.0, 0.015, -0.15)
		name_lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		name_lbl.font_size = 28
		name_lbl.outline_size = 0
		name_lbl.pixel_size = 0.0022
		name_lbl.modulate = Color(0.45, 0.95, 0.45, 1.0) if pid == local_player_id else Color(0.95, 0.85, 0.55, 1.0)
		root.add_child(name_lbl)
		MagicRules.apply_label3d_shadow(name_lbl, Vector3(0.009, -0.011, -0.002), 0.80)

		var life_lbl := Label3D.new()
		if BELEREN_FONT: life_lbl.font = BELEREN_FONT
		life_lbl.text = str(player_life.get(pid, 40))
		life_lbl.position = Vector3(0.0, 0.015, 0.01)
		life_lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		life_lbl.font_size = 56
		life_lbl.outline_size = 0
		life_lbl.pixel_size = 0.0028
		life_lbl.modulate = Color(1.0, 1.0, 1.0, 1.0)
		root.add_child(life_lbl)
		MagicRules.apply_label3d_shadow(life_lbl, Vector3(0.012, -0.015, -0.002), 0.85)

		var cmd_lbl := Label3D.new()
		if BELEREN_FONT: cmd_lbl.font = BELEREN_FONT
		cmd_lbl.text = ""
		cmd_lbl.position = Vector3(0.0, 0.015, 0.13)
		cmd_lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		cmd_lbl.font_size = 20
		cmd_lbl.outline_size = 0
		cmd_lbl.pixel_size = 0.0020
		cmd_lbl.modulate = Color(1.0, 0.55, 0.45, 1.0)
		root.add_child(cmd_lbl)
		MagicRules.apply_label3d_shadow(cmd_lbl, Vector3(0.008, -0.010, -0.002), 0.80)

		var st_lbl := Label3D.new()
		if BELEREN_FONT: st_lbl.font = BELEREN_FONT
		st_lbl.text = ""
		st_lbl.position = Vector3(0.0, 0.015, 0.21)
		st_lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		st_lbl.font_size = 16
		st_lbl.outline_size = 0
		st_lbl.pixel_size = 0.0019
		st_lbl.modulate = Color(0.55, 0.90, 1.0, 1.0)
		root.add_child(st_lbl)
		MagicRules.apply_label3d_shadow(st_lbl, Vector3(0.007, -0.009, -0.002), 0.80)
		command_info_stations[pid] = {"root": root, "name": name_lbl, "life": life_lbl, "cmd": cmd_lbl, "status": st_lbl, "border_mat": b_mat}

const TABLE_SETTINGS_PATH := "user://table_settings.json"
const TABLE_SURFACES := ["classic_felt", "dark_slate", "wood", "starfield", "crimson_velvet", "emerald_marble", "obsidian_grid", "parchment", "marble", "frosted_glass", "grassy_field", "sand", "dirt", "ocean"]
var current_playmat_theme: String = "classic_felt"
var organic_card_jitter: bool = true
var _active_table_mat: StandardMaterial3D = null
var _surface_anim_t: float = 0.0
var suppress_combat_damage_popups: bool = false
var _had_arcs_last_frame: bool = false
var players_damaged_this_turn: Dictionary = {}
var eot_mana_bonuses: Array[Dictionary] = []
var match_stats: Dictionary = {1: {"damage_dealt": 0, "spells_cast": 0, "cards_drawn": 0}, 2: {"damage_dealt": 0, "spells_cast": 0, "cards_drawn": 0}, 3: {"damage_dealt": 0, "spells_cast": 0, "cards_drawn": 0}, 4: {"damage_dealt": 0, "spells_cast": 0, "cards_drawn": 0}}

func record_match_stat(pid: int, key: String, delta: int = 1) -> void:
	if not match_stats.has(pid):
		match_stats[pid] = {"damage_dealt": 0, "spells_cast": 0, "cards_drawn": 0}
	match_stats[pid][key] = int(match_stats[pid].get(key, 0)) + delta

func _load_table_settings() -> void:
	if FileAccess.file_exists(TABLE_SETTINGS_PATH):
		var f := FileAccess.open(TABLE_SETTINGS_PATH, FileAccess.READ)
		if f:
			var j := JSON.new()
			if j.parse(f.get_as_text()) == OK and j.get_data() is Dictionary:
				var d: Dictionary = j.get_data()
				var loaded_t := str(d.get("playmat_theme", "classic_felt"))
				current_playmat_theme = loaded_t if loaded_t in TABLE_SURFACES else "classic_felt"
				organic_card_jitter = bool(d.get("organic_card_jitter", true))

func _save_table_settings() -> void:
	var f := FileAccess.open(TABLE_SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"playmat_theme": current_playmat_theme, "organic_card_jitter": organic_card_jitter}))

func apply_playmat_theme(theme_id: String, _unused: String = "") -> void:
	current_playmat_theme = theme_id if theme_id in TABLE_SURFACES else "classic_felt"
	_save_table_settings()
	var table_mesh: MeshInstance3D = get_node_or_null("tableSurface")
	if not table_mesh: return
	var mat := StandardMaterial3D.new()
	match current_playmat_theme:
		"dark_slate":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var fnl := FastNoiseLite.new(); fnl.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; fnl.frequency = 0.018; fnl.fractal_octaves = 5
			var f2 := FastNoiseLite.new(); f2.seed = 91; f2.frequency = 0.09
			for y in range(512):
				for x in range(512):
					var n := clampf((fnl.get_noise_2d(x * 0.8, y * 1.4) + 0.5) * 0.72 + (f2.get_noise_2d(x, y) + 0.5) * 0.28, 0.0, 1.0)
					var cleft := smoothstep(0.47, 0.51, absf(fnl.get_noise_2d(x * 0.3 + 40, y * 0.6))) * 0.06
					img.set_pixel(x, y, Color(lerpf(0.11, 0.22, n) - cleft, lerpf(0.13, 0.25, n) - cleft, lerpf(0.17, 0.30, n) - cleft))
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.72
			mat.uv1_scale = Vector3(3, 3, 1)
		"wood":
			var wimg := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var wnl := FastNoiseLite.new(); wnl.frequency = 0.012; wnl.fractal_octaves = 4
			for wy in range(512):
				var plank_idx := int(float(wy) / 128.0)
				var seam := (wy % 128) < 2
				var plank_shift := float((plank_idx * 73) % 100)
				for wx in range(512):
					if seam:
						wimg.set_pixel(wx, wy, Color(0.11, 0.06, 0.03)); continue
					var n_val := wnl.get_noise_2d(float(wx) * 0.18 + plank_shift, float(wy) * 2.2)
					var ring := sin((float(wy) * 0.22 + n_val * 14.0)) * 0.5 + 0.5
					var grain := clampf(ring * 0.65 + (n_val + 0.5) * 0.35, 0.0, 1.0)
					wimg.set_pixel(wx, wy, Color(lerpf(0.24, 0.48, grain), lerpf(0.13, 0.27, grain), lerpf(0.06, 0.13, grain)))
			mat.albedo_texture = ImageTexture.create_from_image(wimg)
			mat.roughness = 0.46
			mat.uv1_scale = Vector3(3, 3, 1)
		"starfield":
			var simg := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var neb := FastNoiseLite.new(); neb.frequency = 0.008; neb.fractal_octaves = 4
			for y in range(512):
				for x in range(512):
					var n1 := clampf(neb.get_noise_2d(x, y) + 0.4, 0.0, 1.0)
					var n2 := clampf(neb.get_noise_2d(x + 210, y - 140) + 0.3, 0.0, 1.0)
					simg.set_pixel(x, y, Color(0.03 + n2 * 0.10, 0.04 + n1 * 0.06, 0.10 + n1 * 0.16 + n2 * 0.08))
			var rng := RandomNumberGenerator.new(); rng.seed = 42
			for _s in range(420):
				var sx := rng.randi_range(2, 509); var sy := rng.randi_range(2, 509)
				var br := rng.randf_range(0.50, 1.0)
				var star_col := Color(br * 0.88, br * 0.93, br)
				simg.set_pixel(sx, sy, star_col)
				if br > 0.86:
					for ox in [-1, 1]:
						simg.set_pixel(sx + ox, sy, star_col * 0.55)
						simg.set_pixel(sx, sy + ox, star_col * 0.55)
			mat.albedo_texture = ImageTexture.create_from_image(simg)
			mat.roughness = 0.35
			mat.uv1_scale = Vector3(3, 3, 1)
		"crimson_velvet":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var fnl := FastNoiseLite.new(); fnl.frequency = 0.015; fnl.fractal_octaves = 4
			var weave := FastNoiseLite.new(); weave.seed = 17; weave.frequency = 0.35
			for y in range(512):
				for x in range(512):
					var crush := clampf(fnl.get_noise_2d(x, y) + 0.5, 0.0, 1.0)
					var nap := (weave.get_noise_2d(x, y) + 0.5) * 0.14
					var v := clampf(crush * 0.82 + nap, 0.0, 1.0)
					img.set_pixel(x, y, Color(lerpf(0.18, 0.46, v), lerpf(0.03, 0.09, v), lerpf(0.05, 0.13, v)))
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.86
			mat.uv1_scale = Vector3(4, 4, 1)
		"emerald_marble":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var fnl := FastNoiseLite.new(); fnl.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; fnl.frequency = 0.014; fnl.fractal_octaves = 5
			for y in range(512):
				for x in range(512):
					var base_n := clampf(fnl.get_noise_2d(x * 0.7, y * 0.7) + 0.5, 0.0, 1.0)
					var turb := fnl.get_noise_2d(x * 1.3 + 120, y * 1.3 - 80) * 10.0
					var vein := pow(clampf(1.0 - absf(sin((float(x) * 0.02 + float(y) * 0.015) + turb)), 0.0, 1.0), 10.0)
					var col := Color(lerpf(0.04, 0.14, base_n), lerpf(0.18, 0.36, base_n), lerpf(0.12, 0.25, base_n))
					col = col.lerp(Color(0.72, 0.88, 0.78), vein * 0.75)
					img.set_pixel(x, y, col)
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.18
			mat.clearcoat = 0.72
			mat.uv1_scale = Vector3(3, 3, 1)
		"obsidian_grid":
			var gimg := Image.create(256, 256, false, Image.FORMAT_RGB8)
			var fnl := FastNoiseLite.new(); fnl.frequency = 0.03
			for y in range(256):
				for x in range(256):
					var is_line := (x % 64) < 2 or (y % 64) < 2
					if is_line:
						gimg.set_pixel(x, y, Color(0.14, 0.38, 0.48))
					else:
						var v := clampf((fnl.get_noise_2d(x, y) + 0.5) * 0.05, 0.0, 0.06)
						gimg.set_pixel(x, y, Color(0.03 + v, 0.04 + v, 0.07 + v))
			mat.albedo_texture = ImageTexture.create_from_image(gimg)
			mat.roughness = 0.16
			mat.clearcoat = 0.75
			mat.uv1_scale = Vector3(6, 6, 1)
		"parchment":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var fnl := FastNoiseLite.new(); fnl.frequency = 0.02; fnl.fractal_octaves = 5
			var fib := FastNoiseLite.new(); fib.seed = 33; fib.frequency = 0.22
			for y in range(512):
				for x in range(512):
					var n := clampf(fnl.get_noise_2d(x, y) + 0.5, 0.0, 1.0)
					var f := (fib.get_noise_2d(x * 1.8, y * 0.6) + 0.5) * 0.12
					var v := clampf(n * 0.85 + f, 0.0, 1.0)
					img.set_pixel(x, y, Color(lerpf(0.62, 0.82, v), lerpf(0.50, 0.71, v), lerpf(0.33, 0.52, v)))
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.84
			mat.uv1_scale = Vector3(3, 3, 1)
		"marble":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var fnl := FastNoiseLite.new(); fnl.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; fnl.frequency = 0.012; fnl.fractal_octaves = 5
			for y in range(512):
				for x in range(512):
					var base_n := clampf(fnl.get_noise_2d(x * 0.5, y * 0.5) + 0.5, 0.0, 1.0)
					var turb := fnl.get_noise_2d(x * 1.4, y * 1.4) * 11.0
					var vein := pow(clampf(1.0 - absf(sin((float(x) * 0.018 + float(y) * 0.022) + turb)), 0.0, 1.0), 12.0)
					var col := Color(lerpf(0.82, 0.94, base_n), lerpf(0.82, 0.94, base_n), lerpf(0.84, 0.96, base_n))
					col = col.lerp(Color(0.32, 0.34, 0.38), vein * 0.82)
					img.set_pixel(x, y, col)
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.14
			mat.clearcoat = 0.80
			mat.uv1_scale = Vector3(3, 3, 1)
		"frosted_glass":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var fnl := FastNoiseLite.new(); fnl.frequency = 0.012; fnl.fractal_octaves = 3
			var frost := FastNoiseLite.new(); frost.seed = 77; frost.frequency = 0.45
			for y in range(512):
				for x in range(512):
					var wave := clampf(fnl.get_noise_2d(x, y) + 0.5, 0.0, 1.0)
					var grain := (frost.get_noise_2d(x, y) + 0.5) * 0.18
					var v := clampf(wave * 0.72 + grain, 0.0, 1.0)
					img.set_pixel(x, y, Color(lerpf(0.66, 0.82, v), lerpf(0.78, 0.90, v), lerpf(0.86, 0.96, v)))
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.28
			mat.clearcoat = 0.55
			mat.uv1_scale = Vector3(3, 3, 1)
		"grassy_field":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var patch := FastNoiseLite.new(); patch.frequency = 0.014; patch.fractal_octaves = 4
			var blade := FastNoiseLite.new(); blade.seed = 55; blade.frequency = 0.35
			for y in range(512):
				for x in range(512):
					var p := clampf(patch.get_noise_2d(x, y) + 0.5, 0.0, 1.0)
					var b := clampf(blade.get_noise_2d(x * 2.2, y * 0.7) + 0.5, 0.0, 1.0)
					var v := clampf(p * 0.45 + b * 0.55, 0.0, 1.0)
					img.set_pixel(x, y, Color(lerpf(0.11, 0.27, v), lerpf(0.24, 0.49, v), lerpf(0.07, 0.16, v)))
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.90
			mat.uv1_scale = Vector3(4, 4, 1)
		"sand":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var dune := FastNoiseLite.new(); dune.frequency = 0.015; dune.fractal_octaves = 3
			var grit := FastNoiseLite.new(); grit.seed = 19; grit.frequency = 0.55
			for y in range(512):
				for x in range(512):
					var rip := sin(float(y) * 0.12 + dune.get_noise_2d(x, y) * 6.0) * 0.5 + 0.5
					var sp := (grit.get_noise_2d(x, y) + 0.5) * 0.22
					var v := clampf(rip * 0.70 + sp, 0.0, 1.0)
					img.set_pixel(x, y, Color(lerpf(0.68, 0.87, v), lerpf(0.57, 0.76, v), lerpf(0.39, 0.55, v)))
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.88
			mat.uv1_scale = Vector3(4, 4, 1)
		"dirt":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var soil := FastNoiseLite.new(); soil.frequency = 0.025; soil.fractal_octaves = 5
			var peb := FastNoiseLite.new(); peb.seed = 64; peb.frequency = 0.25
			for y in range(512):
				for x in range(512):
					var s := clampf(soil.get_noise_2d(x, y) + 0.5, 0.0, 1.0)
					var p := clampf(peb.get_noise_2d(x, y) + 0.5, 0.0, 1.0)
					var v := clampf(s * 0.65 + p * 0.35, 0.0, 1.0)
					img.set_pixel(x, y, Color(lerpf(0.20, 0.39, v), lerpf(0.14, 0.27, v), lerpf(0.09, 0.17, v)))
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.94
			mat.uv1_scale = Vector3(4, 4, 1)
		"ocean":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var wv := FastNoiseLite.new(); wv.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; wv.frequency = 0.02; wv.fractal_octaves = 4
			var caus := FastNoiseLite.new(); caus.seed = 88; caus.frequency = 0.045; caus.fractal_type = FastNoiseLite.FRACTAL_RIDGED
			for y in range(512):
				for x in range(512):
					var swell := clampf(wv.get_noise_2d(x * 0.8, y * 1.4) + 0.5, 0.0, 1.0)
					var crest := pow(clampf(1.0 - absf(caus.get_noise_2d(x, y)), 0.0, 1.0), 4.0)
					var col := Color(lerpf(0.03, 0.08, swell), lerpf(0.18, 0.40, swell), lerpf(0.36, 0.62, swell))
					col = col.lerp(Color(0.70, 0.90, 0.98), crest * 0.45)
					img.set_pixel(x, y, col)
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.15
			mat.clearcoat = 0.78
			mat.uv1_scale = Vector3(4, 4, 1)
		_:
			mat.albedo_texture = load("res://tableSurface.jpg")
			mat.roughness = 0.65
	if mat.albedo_texture != null:
		var base_img := mat.albedo_texture.get_image()
		if base_img and not base_img.is_empty():
			var n_img := base_img.duplicate()
			if n_img.is_compressed(): n_img.decompress()
			n_img.bump_map_to_normal_map(1.8)
			mat.normal_enabled = true
			mat.normal_texture = ImageTexture.create_from_image(n_img)
			mat.normal_scale = 0.50 if current_playmat_theme in ["ocean", "sand", "dirt", "wood"] else 0.28
	_active_table_mat = mat
	table_mesh.set_surface_override_material(0, mat)
	_ensure_table_edge_trim(table_mesh)

func spawn_impact_vfx(world_pos: Vector3, col: Color, scale_mult: float = 1.0) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.22 * scale_mult
	torus.outer_radius = 0.30 * scale_mult
	ring.mesh = torus
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(col.r, col.g, col.b, 0.9)
	ring.material_override = rmat
	add_child(ring)
	ring.global_position = world_pos + Vector3(0.0, 0.08, 0.0)
	ring.scale = Vector3(0.35, 1.0, 0.35)
	var rtw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	rtw.tween_property(ring, "scale", Vector3(2.4 * scale_mult, 0.5, 2.4 * scale_mult), 0.42)
	rtw.tween_property(rmat, "albedo_color:a", 0.0, 0.42)
	rtw.chain().tween_callback(func():
		if is_instance_valid(ring): ring.queue_free()
	)
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.06, 0.06, 0.06) * scale_mult
	for i in range(10):
		var sp := MeshInstance3D.new()
		sp.mesh = spark_mesh
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.albedo_color = col
		sp.material_override = smat
		add_child(sp)
		sp.global_position = world_pos + Vector3(0.0, 0.12, 0.0)
		var ang := float(i) * (TAU / 10.0) + randf_range(-0.2, 0.2)
		var dist := randf_range(0.55, 1.15) * scale_mult
		var dest := sp.global_position + Vector3(cos(ang) * dist, randf_range(0.25, 0.65), sin(ang) * dist)
		var stw := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		stw.tween_property(sp, "global_position", dest, 0.40)
		stw.tween_property(sp, "scale", Vector3(0.1, 0.1, 0.1), 0.40)
		stw.tween_property(smat, "albedo_color:a", 0.0, 0.40)
		stw.chain().tween_callback(func():
			if is_instance_valid(sp): sp.queue_free()
		)

func spawn_floating_3d_text(target: Variant, text_str: String, col: Color) -> void:
	var world_pos := Vector3.ZERO
	if target is Node3D and is_instance_valid(target):
		world_pos = (target as Node3D).global_position + Vector3(0.0, 0.45, 0.0)
	elif target is int and command_info_stations.has(int(target)):
		var root_n: Node3D = command_info_stations[int(target)].get("root", null)
		if is_instance_valid(root_n):
			world_pos = root_n.global_position + Vector3(0.0, 0.35, 0.0)
		else: return
	else:
		return
	var lbl := Label3D.new()
	if BELEREN_FONT: lbl.font = BELEREN_FONT
	lbl.text = text_str
	lbl.font_size = 54
	lbl.outline_size = 0
	lbl.pixel_size = 0.0045
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.modulate = col
	add_child(lbl)
	var flt_sh := MagicRules.apply_label3d_shadow(lbl, Vector3(0.016, -0.018, -0.002), 0.82)
	lbl.global_position = world_pos
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "global_position", world_pos + Vector3(0.0, 0.72, 0.0), 1.05)
	tw.tween_property(lbl, "modulate:a", 0.0, 1.05).set_delay(0.25)
	if flt_sh:
		tw.tween_property(flt_sh, "modulate:a", 0.0, 1.05).set_delay(0.25)
	tw.chain().tween_callback(func():
		if is_instance_valid(lbl): lbl.queue_free()
	)

func refresh_command_info_stations() -> void:
	var act_pid: int = turn_manager.active_player_id if turn_manager else 1
	for pid in command_info_stations.keys():
		var st: Dictionary = command_info_stations[pid]
		var name_lbl: Label3D = st["name"]
		var life_lbl: Label3D = st["life"]
		var cmd_lbl: Label3D = st["cmd"]
		if is_instance_valid(name_lbl):
			MagicRules.sync_label3d_shadow(name_lbl, get_player_display_name(pid))
		var cur_life: int = int(player_life.get(pid, 40))
		if is_instance_valid(life_lbl):
			MagicRules.sync_label3d_shadow(life_lbl, "DEAD" if cur_life <= 0 else str(cur_life))
			if cur_life <= 0:
				life_lbl.modulate = Color(0.95, 0.3, 0.3, 1.0)
			else:
				life_lbl.modulate = Color(1.0, 1.0, 1.0, 1.0)
		if is_instance_valid(cmd_lbl):
			var cmd_map: Dictionary = commander_damage.get(pid, {})
			var parts: Array[String] = []
			for cmd_card in cmd_map.keys():
				var amt := int(cmd_map[cmd_card])
				if amt > 0 and is_instance_valid(cmd_card):
					parts.append("%s %d" % [str(cmd_card.card_data.get("name", "Cmd")).split(" ")[0], amt])
			MagicRules.sync_label3d_shadow(cmd_lbl, ("Cmd: " + " · ".join(parts)) if not parts.is_empty() else "")
		var st_lbl: Label3D = st.get("status", null)
		if st_lbl and is_instance_valid(st_lbl):
			var s_parts: Array[String] = []
			if monarch_player_id == pid: s_parts.append("Monarch")
			if initiative_player_id == pid: s_parts.append("Initiative")
			for ps in player_statuses.get(pid, []):
				s_parts.append(str(ps))
			var p_cnts: Dictionary = player_counters.get(pid, {})
			for ck in p_cnts.keys():
				var cv: int = int(p_cnts[ck])
				if cv > 0: s_parts.append("%s: %d" % [str(ck).capitalize(), cv])
			var d_info: Dictionary = player_dungeons.get(pid, {})
			if not d_info.is_empty():
				s_parts.append("%s (Rm %d)" % [str(d_info.get("name", "Dungeon")).left(12), int(d_info.get("room", 1))])
			MagicRules.sync_label3d_shadow(st_lbl, " · ".join(s_parts))
		var b_mat: StandardMaterial3D = st.get("border_mat", null)
		if b_mat:
			if cur_life <= 0:
				b_mat.albedo_color = Color(0.28, 0.16, 0.16, 1.0)
				b_mat.emission_enabled = false
			elif int(pid) == act_pid:
				var glow_col := Color(0.35, 0.95, 0.55)
				b_mat.albedo_color = glow_col
				b_mat.emission_enabled = true
				b_mat.emission = glow_col
				b_mat.emission_energy_multiplier = 0.85
			else:
				b_mat.albedo_color = UI_BORDER
				b_mat.emission_enabled = false

func setup_tabletop_layout() -> void:
	central_stack_anchor = _create_anchor("CentralStack", Vector3(0.0, 0.55, 0.0))
	_setup_command_info_stations()
	var configs := [
		{"id": 1, "station_pos": Vector3(0.0, 0.0, 5.95), "rotation_y": 0.0, "lib": Vector3(-3.85, 0.01, -1.65), "gy": Vector3(-3.85, 0.01, 0.15), "cmd": Vector3(-2.75, 0.01, -3.15), "hand_pos": Vector3(0.0, -1.0, 1.3)},
		{"id": 2, "station_pos": Vector3(5.95, 0.0, 0.0), "rotation_y": -PI / 2.0, "lib": Vector3(-3.85, 0.01, 10.25), "gy": Vector3(-3.85, 0.01, 12.05), "cmd": Vector3(-2.75, 0.01, 8.75), "hand_pos": Vector3(8.05, -1.0, 0.0)},
		{"id": 3, "station_pos": Vector3(0.0, 0.0, -5.95), "rotation_y": PI, "lib": Vector3(-3.85, 0.01, -1.65), "gy": Vector3(-3.85, 0.01, 0.15), "cmd": Vector3(-2.75, 0.01, -3.15), "hand_pos": Vector3(0.0, -1.0, -7.25)},
		{"id": 4, "station_pos": Vector3(-5.95, 0.0, 0.0), "rotation_y": PI / 2.0, "lib": Vector3(-3.85, 0.01, 10.25), "gy": Vector3(-3.85, 0.01, 12.05), "cmd": Vector3(-2.75, 0.01, 8.75), "hand_pos": Vector3(-8.05, -1.0, 0.0)}
	]
	for cfg in configs:
		var pid: int = cfg["id"]
		var station := Node3D.new()
		station.name = "Player_%d_Station" % pid
		station.position = cfg["station_pos"]
		station.rotation.y = cfg["rotation_y"]
		add_child(station)

		var lib_anchor := _create_anchor_child("LibraryAnchor", cfg["lib"], station)
		var gy_anchor := _create_anchor_child("GraveyardAnchor", cfg["gy"], station)
		var cmd_anchor := _create_anchor_child("CommandZoneAnchor", cfg["cmd"], station)
		var exile_anc := _create_anchor_child("ExileAnchor", cfg["gy"] + Vector3(-1.1, 0.0, 0.0), station)
		var mid_z: float = (cfg["lib"].z + cfg["gy"].z) * 0.5
		var lands_anc := _create_anchor_child("BattlefieldLandsAnchor", Vector3(0.0, 0.028, cfg["gy"].z + 0.20), station)
		var support_anc := _create_anchor_child("BattlefieldSupportAnchor", Vector3(0.0, 0.028, mid_z), station)
		var non_lands_anc := _create_anchor_child("BattlefieldNonLandsAnchor", Vector3(0.0, 0.028, cfg["lib"].z - 0.20), station)

		var pm_mesh := MeshInstance3D.new()
		pm_mesh.name = "Player_%d_Playmat" % pid
		pm_mesh.mesh = _get_rounded_playmat_base_mesh()
		var edge_mat := StandardMaterial3D.new()
		edge_mat.albedo_color = Color(0.06, 0.07, 0.09, 1.0)
		edge_mat.roughness = 0.88
		pm_mesh.set_surface_override_material(0, edge_mat)

		var top_art := MeshInstance3D.new()
		top_art.name = "TopArt"
		var pm_plane := PlaneMesh.new()
		pm_plane.size = Vector2(6.2, 3.45)
		top_art.mesh = pm_plane
		top_art.position = Vector3(0.0, 0.0094, 0.0)
		top_art.set_surface_override_material(0, _create_playmat_art_material(_get_default_player_playmat_texture()))
		pm_mesh.add_child(top_art)
		if pid == local_player_id:
			add_child(pm_mesh)
			pm_mesh.position = Vector3(0.0, 0.009, 5.20)
		else:
			station.add_child(pm_mesh)
			pm_mesh.position = Vector3(0.0, 0.009, (cfg["gy"].z + cfg["lib"].z) * 0.5)
		player_playmat_meshes[pid] = pm_mesh

		var hand_cont: Node3D = null
		if pid == local_player_id:
			hand_cont = _create_anchor_child("HandContainer", cfg["hand_pos"], station)
		else:
			# Instantiate placeholder Camera3D + HandContainer for opponent stations
			var opp_cam := Camera3D.new()
			opp_cam.name = "Player_%d_Camera" % pid
			opp_cam.current = false
			opp_cam.position = Vector3(0.0, 2.6, cfg["gy"].z + 2.2)
			opp_cam.rotation = Vector3(deg_to_rad(-51.0), 0.0, 0.0)
			station.add_child(opp_cam)
			player_cameras[pid] = opp_cam
			hand_cont = _create_anchor_child("HandContainer", Vector3(0.0, -0.9, -1.5), opp_cam)

		var lib_lbl: Label3D = null
		var gy_lbl: Label3D = null
		var ex_lbl: Label3D = null
		if pid != local_player_id:
			lib_lbl = _create_3d_label("LibraryCountLabel", lib_anchor, Color(1, 0.9, 0.6, 1))
			gy_lbl = _create_3d_label("GraveyardCountLabel", gy_anchor, Color(1, 1, 1, 1))
			ex_lbl = _create_3d_label("ExileCountLabel", exile_anc, Color(0.7, 0.7, 0.8, 1))
			_create_zone_click_area(gy_anchor, pid, "graveyard")
			_create_zone_click_area(exile_anc, pid, "exile")

		player_stations[pid] = {
			"station": station, "library": lib_anchor, "graveyard": gy_anchor,
			"command_zone": cmd_anchor, "exile": exile_anc,
			"lands_anchor": lands_anc, "support_anchor": support_anc, "non_lands_anchor": non_lands_anc,
			"hand_container": hand_cont, "config": cfg
		}
		player_zone_labels[pid] = {"library": lib_lbl, "graveyard": gy_lbl, "exile": ex_lbl}
		player_libraries[pid] = []; player_graveyards[pid] = []; player_exile[pid] = []; player_hands[pid] = []
		player_command_zones[pid] = []; player_battlefield_lands[pid] = []; player_battlefield_non_lands[pid] = []
		player_hand_containers[pid] = hand_cont

func connect_card_signals(card_node: Node3D) -> void:
	if card_node.has_signal("card_played") and not card_node.card_played.is_connected(_on_card_played):
		card_node.card_played.connect(_on_card_played)
	if card_node.has_signal("card_reordered") and not card_node.card_reordered.is_connected(_reorder_hand_card):
		card_node.card_reordered.connect(_reorder_hand_card)
	if card_node.has_signal("card_clicked_on_battlefield") and not card_node.card_clicked_on_battlefield.is_connected(_on_card_clicked_on_battlefield):
		card_node.card_clicked_on_battlefield.connect(_on_card_clicked_on_battlefield)
	if card_node.has_signal("card_hovered") and not card_node.card_hovered.is_connected(_on_card_hovered):
		card_node.card_hovered.connect(_on_card_hovered)
	if card_node.has_signal("card_unhovered") and not card_node.card_unhovered.is_connected(_on_card_unhovered):
		card_node.card_unhovered.connect(_on_card_unhovered)

func _get_card_texture(card: Node3D) -> Texture2D:
	if card.has_method("get_active_texture"):
		var active_tex: Texture2D = card.get_active_texture()
		if active_tex != null: return active_tex
	if "stored_front_texture" in card and card.stored_front_texture != null:
		return card.stored_front_texture
	var front_face_node := card.get_node_or_null("FrontFace")
	if front_face_node and front_face_node is MeshInstance3D:
		var mat := front_face_node.material_override as ShaderMaterial
		if mat:
			var shader_tex = mat.get_shader_parameter("front_tex")
			if shader_tex is Texture2D and shader_tex != card.get("LOCAL_CARD_BACK"):
				return shader_tex
	var front_url: String = card.card_data.get("image_url", "")
	if front_url.is_empty() and card.card_data.get("card_faces") is Array and not card.card_data["card_faces"].is_empty():
		var face: Dictionary = card.card_data["card_faces"][0]
		var uris: Dictionary = face.get("image_uris", {})
		front_url = uris.get("normal", uris.get("small", ""))
	if not front_url.is_empty():
		return CardManager.get_cached_image_texture(front_url)
	return null

# --- PROXY METHODS FOR MANAGERS & ABILITY RESOLVER ---

func draw_card() -> void:
	if not RulesReplacementAndStatic.can_player_draw_more(local_player_id, int(draws_by_player_this_turn.get(local_player_id, 0)), self):
		return
	draws_by_player_this_turn[local_player_id] = int(draws_by_player_this_turn.get(local_player_id, 0)) + 1
	var dredge_cands: Array[Node3D] = []
	for gc in graveyard_stack:
		if is_instance_valid(gc) and "parsed_abilities" in gc:
			var dr_n: int = int(gc.parsed_abilities.get("kw_numbers", {}).get("dredge", 0))
			if dr_n > 0 and library_stack.size() >= dr_n:
				dredge_cands.append(gc)
	if not dredge_cands.is_empty() and hud_manager and hud_manager.has_method("open_choice_popup"):
		var opts: Array[String] = ["Draw Normally"]
		for dc in dredge_cands:
			var dn: int = int(dc.parsed_abilities.get("kw_numbers", {}).get("dredge", 0))
			opts.append("Dredge %d (%s)" % [dn, str(dc.card_data.get("name", "Card"))])
		hud_manager.open_choice_popup("DREDGE — REPLACE DRAW?", opts, func(di: int):
			if di == 0:
				zone_manager.draw_card()
			else:
				var pick_c := dredge_cands[di - 1]
				if is_instance_valid(pick_c):
					var dn: int = int(pick_c.parsed_abilities.get("kw_numbers", {}).get("dredge", 0))
					for _m in range(dn):
						if not library_stack.is_empty():
							zone_manager.move_to_graveyard(library_stack.pop_back())
					graveyard_stack.erase(pick_c)
					zone_manager.move_to_hand(pick_c)
		)
		return
	zone_manager.draw_card()
func _draw_opponent_card(pid: int) -> void:
	if not RulesReplacementAndStatic.can_player_draw_more(pid, int(draws_by_player_this_turn.get(pid, 0)), self):
		return
	draws_by_player_this_turn[pid] = int(draws_by_player_this_turn.get(pid, 0)) + 1
	zone_manager.draw_opponent_card(pid)
func _on_card_to_graveyard(card_node: Node3D) -> void: zone_manager.move_to_graveyard(card_node)
func _on_card_to_exile(card_node: Node3D) -> void: zone_manager.move_to_exile(card_node)
func _on_card_returned_to_hand(card_node: Node3D) -> void: zone_manager.move_to_hand(card_node)
func update_hand_positions(anim: bool = false) -> void: zone_manager.update_hand_positions(anim)
func update_mana_ui() -> void: hud_manager.update_mana_ui()
func show_mana_choice_popup(card_node: Node3D, colors: Array) -> void: hud_manager.show_mana_choice_popup(card_node, colors)

func has_controlled_commander(pid: int) -> bool:
	for p in battlefield_non_lands + battlefield_lands:
		if is_instance_valid(p) and p.is_on_battlefield and get_card_controller_id(p) == pid and p.has_meta("is_commander") and bool(p.get_meta("is_commander")):
			return true
	return false

func modify_life(player_id: int, amount: int, from_network: bool = false) -> void:
	if amount != 0 and "Life Locked" in player_statuses.get(player_id, []):
		return
	if amount > 0 and not RulesReplacementAndStatic.can_player_gain_life(player_id, self):
		return
	if amount < 0 and turn_manager and player_id != turn_manager.active_player_id:
		opponents_lost_life_this_turn = true
		var act_p := turn_manager.active_player_id
		var spd_now := int(player_counters.get(act_p, {}).get("speed", 0))
		if spd_now >= 1 and spd_now < 4 and not has_meta("speed_gained_turn_" + str(turn_manager.turn_number)):
			set_meta("speed_gained_turn_" + str(turn_manager.turn_number), true)
			modify_player_counter(act_p, "speed", 1)
	if not from_network and is_network_multiplayer() and player_id == local_player_id:
		network_manager.dispatch_game_action("MODIFY_LIFE", {"pid": player_id, "delta": amount})
	player_life[player_id] += amount
	event_ledger.log_event(GameEventLedger.EventType.LIFE_CHANGED, {"player_id": player_id, "delta": amount, "new_life": player_life[player_id]})
	if amount > 0:
		set_meta("trigger_event_amount", amount)
		check_and_queue_triggers("LIFE_GAIN", null, player_id)
	elif amount < 0:
		set_meta("trigger_event_amount", -amount)
		check_and_queue_triggers("LIFE_LOSS", null, player_id)
	EventBus.notify_life_change(player_id, player_life[player_id], amount)
	run_state_based_actions()

func empty_mana_pool() -> void:
	for bk in commander_mana_bonus_pool.keys():
		commander_mana_bonus_pool[bk] = 0
	var keep_all_as_c := false
	var keep_cols: Array[String] = []
	for p in battlefield_non_lands + battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if get_card_controller_id(p) != local_player_id: continue
		var ol := OracleParser.get_active_oracle_text_for_permanent(p).to_lower()
		if "don't lose unspent mana" in ol or "doesn't empty" in ol or "unspent mana doesn't empty" in ol:
			if "becomes colorless" in ol or "as steps and phases end, that mana becomes colorless" in ol:
				keep_all_as_c = true
			for ck in ["white", "blue", "black", "red", "green"]:
				if (ck + " mana doesn't empty") in ol or ("don't lose unspent " + ck) in ol:
					var cmap := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}
					keep_cols.append(cmap[ck])
			if keep_cols.is_empty() and not keep_all_as_c:
				keep_all_as_c = true
	if keep_all_as_c:
		var total_u := 0
		for color in ["W", "U", "B", "R", "G"]:
			total_u += int(mana_pool.get(color, 0))
			mana_pool[color] = 0
		mana_pool["C"] = int(mana_pool.get("C", 0)) + total_u
	else:
		for color in mana_pool.keys():
			if not (color in keep_cols):
				mana_pool[color] = 0
	restricted_mana.clear()
	event_ledger.log_event(GameEventLedger.EventType.MANA_EMPTIED, {})
	EventBus.notify_mana(mana_pool)

func parse_equip_cost(oracle_text: String) -> String:
	var result := EQUIP_COST_REGEX.search(oracle_text)
	return result.get_string(1) if result else ""

func get_taxed_mana_cost(card_node: Node3D) -> String:
	var base_cost: String = card_node.card_data.get("mana_cost", card_node.card_data.get("manaCost", ""))
	var casts: int = int(commander_cast_counts.get(card_node, 0))
	return base_cost if casts == 0 else base_cost + "{2}".repeat(casts)

# --- STATE-BASED ACTIONS & TRIGGERS ---

var _sba_queued: bool = false

func queue_state_based_actions() -> void:
	if _sba_queued: return
	_sba_queued = true
	call_deferred("_run_queued_sba")

func _run_queued_sba() -> void:
	_sba_queued = false
	run_state_based_actions()

func run_state_based_actions() -> void:
	for st_pid in [1, 2, 3, 4]:
		if is_player_eliminated(st_pid): continue
		var has_storied := false
		var hist_cnt := 0
		for p_st in battlefield_lands + battlefield_non_lands:
			if not is_instance_valid(p_st) or not p_st.is_on_battlefield or get_card_controller_id(p_st) != st_pid: continue
			if p_st.has_method("has_keyword") and bool(p_st.has_keyword("storied")): has_storied = true
			var tl_st := MagicRules.get_card_type_line(p_st.card_data).to_lower()
			if "artifact" in tl_st or "saga" in tl_st or "legendary" in tl_st:
				hist_cnt += 1
		if has_storied and hist_cnt >= 3:
			if not player_statuses.has(st_pid): player_statuses[st_pid] = []
			if not ("Enduring Story" in player_statuses[st_pid]):
				player_statuses[st_pid].append("Enduring Story")
				refresh_command_info_stations()
	ContinuousEffectsEngine.recalculate_layers(battlefield_lands, battlefield_non_lands, self)
	var row_changed := false
	for p_rc in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(p_rc) or not p_rc.is_on_battlefield: continue
		var f_rc: int = int(p_rc.get("active_face_index")) if "active_face_index" in p_rc else 0
		var now_c := MagicRules.is_creature(p_rc.card_data, f_rc, p_rc)
		if not p_rc.has_meta("_last_is_creat_row"):
			if now_c != MagicRules.is_creature(p_rc.card_data, f_rc, null):
				row_changed = true
			p_rc.set_meta("_last_is_creat_row", now_c)
		elif bool(p_rc.get_meta("_last_is_creat_row")) != now_c:
			row_changed = true
			p_rc.set_meta("_last_is_creat_row", now_c)
	if row_changed and zone_manager:
		zone_manager.update_battlefield_positions(true)
	var perm_counts := {1: 0, 2: 0, 3: 0, 4: 0}
	var has_ascend := {1: false, 2: false, 3: false, 4: false}
	for p in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(p): continue
		var c_id: int = get_card_controller_id(p)
		perm_counts[c_id] = int(perm_counts.get(c_id, 0)) + 1
		var ot_l := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if "ascend" in ot_l: has_ascend[c_id] = true
		if "daybound" in ot_l:
			if battlefield_day_night.is_empty():
				set_day_night("Day")
			elif battlefield_day_night == "Night" and "active_face_index" in p and int(p.active_face_index) == 0 and p.has_method("transform_card"):
				p.transform_card(1, false)
	for pid_a in [1, 2, 3, 4]:
		if bool(has_ascend.get(pid_a, false)) and int(perm_counts.get(pid_a, 0)) >= 10:
			if not ("City's Blessing" in player_statuses.get(pid_a, [])):
				toggle_player_status(pid_a, "City's Blessing")

	var dead_creatures: Array[Node3D] = []
	var unattached_auras: Array[Node3D] = []

	for card in battlefield_non_lands + battlefield_lands:
		if not is_instance_valid(card): continue
		var type_line := MagicRules.get_card_type_line(card.card_data).to_lower()
		if "aura" in type_line:
			var host: Node3D = card.get("attached_to")
			var enchant_req: String = str(card.parsed_abilities.get("enchant_target", ""))
			if host == null or not is_instance_valid(host) or not host.is_on_battlefield:
				unattached_auras.append(card)
				continue
			elif MagicRules.has_protection_from(host, card):
				unattached_auras.append(card)
				continue
			elif not enchant_req.is_empty() and not MagicRules.is_legal_target(host, enchant_req, get_card_owner_id(card), card):
				zone_manager.detach_card(card)
				continue
		if "custom_counters" in card and card.custom_counters is Dictionary:
			var p1_c: int = int(card.custom_counters.get("+1/+1", 0)) + maxi(0, int(card.get("counter_amount")))
			var m1_c: int = int(card.custom_counters.get("-1/-1", 0)) + maxi(0, -int(card.get("counter_amount")))
			var ann_c: int = mini(p1_c, m1_c)
			if ann_c > 0 and card.has_method("modify_counters"):
				card.custom_counters.erase("+1/+1")
				card.custom_counters.erase("-1/-1")
				card.counter_amount = p1_c - m1_c
				card.plus_counters = card.counter_amount
				card.refresh_visual_status()
		if MagicRules.is_creature(card.card_data, 0, card):
			var tou: int = card.dynamic_toughness
			var dmg: int = card.marked_damage
			var is_indestructible: bool = card.has_method("has_keyword") and bool(card.has_keyword("indestructible"))
			var lethal_damage: bool = (dmg >= tou and tou > 0) or bool(card.get("has_deathtouch_damage"))
			if lethal_damage and not is_indestructible and card.has_method("get_named_counter") and card.get_named_counter("shield") > 0:
				card.modify_named_counter("shield", -1)
				card.marked_damage = 0
				card.has_deathtouch_damage = false
				lethal_damage = false
				card.refresh_visual_status()
			if tou <= 0 or (lethal_damage and not is_indestructible):
				dead_creatures.append(card)
		if "attachments" in card and not card.attachments.is_empty():
			var card_is_creat := MagicRules.is_creature(card.card_data, 0, card)
			for att_c in card.attachments.duplicate():
				if is_instance_valid(att_c) and "equipment" in MagicRules.get_card_type_line(att_c.card_data).to_lower():
					if not card_is_creat or MagicRules.has_protection_from(card, att_c):
						zone_manager.detach_card(att_c)
		if "planeswalker" in type_line:
			var loy: int = card.get_named_counter("loyalty") if card.has_method("get_named_counter") else 0
			if loy <= 0:
				dead_creatures.append(card)
		if "battle" in type_line:
			var def_c: int = card.get_named_counter("defense") if card.has_method("get_named_counter") else 0
			if def_c <= 0:
				dead_creatures.append(card)

	for aura in unattached_auras:
		zone_manager.move_to_graveyard(aura)

	for dead in dead_creatures:
		RulesReplacementAndStatic.snapshot_lki(dead, self)
		EventBus.notify_die(dead)
		check_and_queue_triggers("DIE", dead)
		zone_manager.move_to_graveyard(dead)

	# Legend Rule (CR 704.5j, with Mirror Box / Mirror Gallery bypass)
	if not _legend_rule_pending:
		var leg_bypass_pids := {}
		for perm_lb in battlefield_lands + battlefield_non_lands:
			if not is_instance_valid(perm_lb) or not perm_lb.is_on_battlefield: continue
			var ol_lb := OracleParser.get_active_oracle_text_for_permanent(perm_lb).to_lower()
			if "legend rule doesn't apply" in ol_lb:
				leg_bypass_pids[get_card_owner_id(perm_lb)] = true
				if not ("you control" in ol_lb):
					for all_p in [1, 2, 3, 4]: leg_bypass_pids[all_p] = true
		var leg_groups: Dictionary = {}
		for perm in battlefield_lands + battlefield_non_lands:
			if not is_instance_valid(perm) or not perm.is_on_battlefield: continue
			var tl := MagicRules.get_card_type_line(perm.card_data).to_lower()
			if "legendary" in tl:
				var p_own := get_card_owner_id(perm)
				if bool(leg_bypass_pids.get(p_own, false)): continue
				var key := "%d|%s" % [p_own, str(perm.card_data.get("name", ""))]
				if not leg_groups.has(key): leg_groups[key] = []
				leg_groups[key].append(perm)
		for key in leg_groups.keys():
			var grp: Array = leg_groups[key]
			if grp.size() > 1:
				var grp_owner := get_card_owner_id(grp[0])
				if grp_owner != local_player_id:
					for k in range(1, grp.size()):
						zone_manager.move_to_graveyard(grp[k])
				else:
					_legend_rule_pending = true
					var labels: Array = []
					for idx in range(grp.size()):
						labels.append("Keep %s #%d" % [str(grp[idx].card_data.get("name", "Legend")), idx + 1])
					hud_manager.open_choice_popup("LEGEND RULE — KEEP ONE", labels, func(keep_idx: int):
						_legend_rule_pending = false
						for idx in range(grp.size()):
							if idx != keep_idx and is_instance_valid(grp[idx]):
								zone_manager.move_to_graveyard(grp[idx])
					)
					break

	if game_started:
		for pid in player_life.keys():
			var lost_by_cmd := false
			var cmd_map: Dictionary = commander_damage.get(pid, {})
			for cmd_card in cmd_map.keys():
				if int(cmd_map[cmd_card]) >= 21:
					lost_by_cmd = true
					break
			var lost_by_poison: bool = int(player_counters.get(pid, {}).get("poison", 0)) >= 10
			var lost_by_deck: bool = bool(drawn_from_empty_library.get(pid, false))
			if player_life[pid] <= 0 or lost_by_cmd or lost_by_poison or lost_by_deck:
				if hud_manager.life_labels.has(pid):
					hud_manager.life_labels[pid].text = "DEAD"
				if not is_player_eliminated(pid):
					_eliminate_player(pid)

	# CR 704.5v (0-defense Battles), CR 704.5s (Saga final-chapter sacrifice), CR 704.5y (Role uniqueness)
	for perm_sba in battlefield_non_lands.duplicate():
		if not is_instance_valid(perm_sba) or not perm_sba.is_on_battlefield: continue
		var tl_sba := MagicRules.get_card_type_line(perm_sba.card_data).to_lower()
		if "battle" in tl_sba and perm_sba.has_method("get_named_counter"):
			if perm_sba.get_named_counter("defense") <= 0 and int(MagicRules.get_card_attribute(perm_sba.card_data, "defense", "0").to_int()) > 0:
				RulesReplacementAndStatic.snapshot_lki(perm_sba, self)
				var b_ctrl := get_card_owner_id(perm_sba)
				if MagicRules.has_multiple_faces(perm_sba.card_data):
					zone_manager.move_to_exile(perm_sba)
					if perm_sba.has_method("set_active_face"): perm_sba.set_active_face(1)
					perm_sba.set_meta("cast_without_paying_mana_cost", true)
					var b_tl := MagicRules.get_card_type_line(perm_sba.card_data, 1).to_lower()
					if "instant" in b_tl or "sorcery" in b_tl:
						exile_stack.erase(perm_sba)
						zone_manager.move_to_stack(perm_sba)
					else:
						exile_stack.erase(perm_sba)
						perm_sba.is_on_battlefield = true
						perm_sba.set_meta("owner_player_id", b_ctrl)
						battlefield_non_lands.append(perm_sba)
						check_and_queue_triggers("ETB", perm_sba)
						zone_manager.update_battlefield_positions(true)
				else:
					zone_manager.move_to_graveyard(perm_sba)
				continue
		if "saga" in tl_sba and perm_sba.has_method("get_named_counter") and "parsed_abilities" in perm_sba:
			var max_ch: int = int(perm_sba.parsed_abilities.get("saga_max_chapter", 0))
			var has_pending_saga := false
			for st_it in active_stack:
				if st_it is StackObject and st_it.source_card == perm_sba:
					has_pending_saga = true
					break
			if max_ch > 0 and perm_sba.get_named_counter("lore") >= max_ch and not has_pending_saga:
				RulesReplacementAndStatic.snapshot_lki(perm_sba, self)
				zone_manager.move_to_graveyard(perm_sba)
				continue
		if "attachments" in perm_sba and perm_sba.attachments.size() > 1:
			var seen_roles := {}
			for r_att in perm_sba.attachments.duplicate():
				if is_instance_valid(r_att) and "role" in MagicRules.get_card_type_line(r_att.card_data).to_lower():
					var r_ctrl: int = get_card_controller_id(r_att)
					if seen_roles.has(r_ctrl):
						zone_manager.move_to_graveyard(seen_roles[r_ctrl])
					seen_roles[r_ctrl] = r_att

	for t in graveyard_stack.duplicate():
		if is_instance_valid(t) and t.get("is_token"):
			graveyard_stack.erase(t)
			t.queue_free()
	for t_ex in exile_stack.duplicate():
		if is_instance_valid(t_ex) and t_ex.get("is_token"):
			exile_stack.erase(t_ex)
			t_ex.queue_free()
	for t_hd in hand_cards.duplicate():
		if is_instance_valid(t_hd) and t_hd.get("is_token"):
			hand_cards.erase(t_hd)
			t_hd.queue_free()

	zone_manager.update_zone_counters()

func _on_phase_changed_triggers(new_phase: int) -> void:
	if new_phase == TurnManager.TurnPhase.UPKEEP:
		var turn_key := "%d_%d" % [turn_manager.turn_number, turn_manager.active_player_id]
		if turn_key != _last_upkeep_trigger_key:
			_last_upkeep_trigger_key = turn_key
			var act_ep: int = turn_manager.active_player_id
			var ep_list: Array = epic_spells_by_player.get(act_ep, [])
			for ep_entry in ep_list:
				var ep_cd: Dictionary = ep_entry.get("card_data", {})
				var ep_ol: String = str(MagicRules.get_card_attribute(ep_cd, "oracle_text", ""))
				var ep_tgt: Variant = ep_entry.get("target", null)
				AbilityResolver.execute_effect_text(ep_ol, null, ep_tgt, self, act_ep)
			check_and_queue_triggers("UPKEEP", null)
	elif new_phase == TurnManager.TurnPhase.DRAW_STEP:
		var draw_key := "%d_%d" % [turn_manager.turn_number, turn_manager.active_player_id]
		if draw_key != _last_draw_step_trigger_key:
			_last_draw_step_trigger_key = draw_key
			check_and_queue_triggers("DRAW_STEP", null, turn_manager.active_player_id)
	elif new_phase == TurnManager.TurnPhase.COMBAT_BEGIN:
		var cb_key := "%d_%d" % [turn_manager.turn_number, turn_manager.active_player_id]
		if cb_key != _last_combat_begin_trigger_key:
			_last_combat_begin_trigger_key = cb_key
			check_and_queue_triggers("COMBAT_BEGIN", null)
	elif new_phase == TurnManager.TurnPhase.PRECOMBAT_MAIN:
		var act_pm: int = turn_manager.active_player_id
		var pd_list: Array = paradigm_spells_by_player.get(act_pm, [])
		for pd_c in pd_list:
			if is_instance_valid(pd_c):
				var pd_eff := str(MagicRules.get_card_attribute(pd_c.card_data, "oracle_text", ""))
				var pd_req := OracleParser.extract_target_requirement(pd_eff)
				if act_pm == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
					hud_manager.open_choice_popup("PARADIGM — %s" % str(pd_c.card_data.get("name", "Spell")).to_upper(), ["Cast Free Copy", "Decline"], func(pi: int):
						if pi == 0 and is_instance_valid(pd_c):
							_push_ability_to_stack(pd_c, {"effect_raw": pd_eff, "target_requirement": pd_req}, "Paradigm Copy")
					)
				else:
					_push_ability_to_stack(pd_c, {"effect_raw": pd_eff, "target_requirement": pd_req}, "Paradigm Copy")
	elif new_phase == TurnManager.TurnPhase.END:
		var end_key := "%d_%d" % [turn_manager.turn_number, turn_manager.active_player_id]
		if end_key != _last_end_step_trigger_key:
			_last_end_step_trigger_key = end_key
			var act_sol: int = turn_manager.active_player_id
			for cs_p in battlefield_non_lands:
				if not is_instance_valid(cs_p) or not cs_p.is_on_battlefield or get_card_controller_id(cs_p) != act_sol: continue
				if not ("parsed_abilities" in cs_p) or cs_p.has_meta("is_solved"): continue
				var to_sol: String = str(cs_p.parsed_abilities.get("case_to_solve", ""))
				if not to_sol.is_empty() and AbilityResolver.evaluate_condition(to_sol, cs_p, self, act_sol):
					cs_p.set_meta("is_solved", true)
					var sol_eff: String = str(cs_p.parsed_abilities.get("case_solved_effect", ""))
					if not sol_eff.is_empty() and ("when this case becomes solved" in sol_eff.to_lower() or "triggered" in sol_eff.to_lower()):
						AbilityResolver.execute_effect_text(sol_eff, cs_p, null, self, act_sol)
			check_and_queue_triggers("END_STEP", null)
			_fire_delayed_end_step_triggers()

func _on_combat_declared_triggers(_attacker: Node3D, _target_pid: int) -> void:
	# Attack triggers queue when all attackers are finalized entering Declare Blockers
	pass

func _on_blocker_declared_triggers(blocker: Node3D, _attacker: Node3D) -> void:
	check_and_queue_triggers("BLOCK", blocker)

func _on_damage_dealt_triggers(source: Node3D, target: Variant, amount: int) -> void:
	if amount > 0 and target is int and is_instance_valid(source):
		check_and_queue_triggers("COMBAT_DAMAGE_PLAYER", source)

func register_delayed_end_step_trigger(effect_raw: String, source_card: Node3D, target_ref: Variant, controller_id: int, only_owners_end_step: bool = false) -> void:
	delayed_end_step_triggers.append({
		"effect_raw": effect_raw,
		"source_card": source_card,
		"target_ref": target_ref,
		"controller_id": controller_id,
		"only_owners_end_step": only_owners_end_step
	})

func _fire_delayed_end_step_triggers() -> void:
	if delayed_end_step_triggers.is_empty(): return
	var act_pid: int = turn_manager.active_player_id if turn_manager else 1
	var remaining: Array[Dictionary] = []
	for dt in delayed_end_step_triggers:
		if bool(dt.get("only_owners_end_step", false)) and int(dt.get("controller_id", 1)) != act_pid:
			remaining.append(dt)
			continue
		var src: Variant = dt.get("source_card", null)
		var tgt: Variant = dt.get("target_ref", null)
		var eff: String = str(dt.get("effect_raw", ""))
		var cid: int = int(dt.get("controller_id", 1))
		if src is Node3D and is_instance_valid(src):
			_push_ability_to_stack(src as Node3D, {"effect_raw": eff, "target_requirement": ""}, "Delayed Trigger", tgt)
		elif tgt is Node3D and is_instance_valid(tgt):
			AbilityResolver.execute_effect_text(eff, tgt as Node3D, tgt, self, cid)
	delayed_end_step_triggers = remaining

func _trigger_saga_chapters(perm: Node3D, lore_val: int) -> void:
	if not is_instance_valid(perm) or not ("parsed_abilities" in perm): return
	var pa: Dictionary = perm.parsed_abilities
	var chapters: Array = pa.get("saga_chapters", [])
	for ch_data in chapters:
		var ch_nums: Array = ch_data.get("chapters", [])
		if lore_val in ch_nums:
			_push_ability_to_stack(perm, ch_data, "Saga Ch.%d" % lore_val)

func advance_sagas_for_player(pid: int) -> void:
	for perm in battlefield_non_lands.duplicate():
		if not is_instance_valid(perm) or not perm.is_on_battlefield: continue
		if get_card_owner_id(perm) != pid: continue
		if not MagicRules.is_saga(perm.card_data): continue
		if perm.has_method("modify_named_counter"):
			perm.modify_named_counter("lore", 1)
		var cur_lore: int = perm.get_named_counter("lore") if perm.has_method("get_named_counter") else 1
		_trigger_saga_chapters(perm, cur_lore)

func check_and_queue_triggers(event_name: String, source_card: Node3D = null, event_player_id: int = -1) -> void:
	if turn_manager and turn_manager.turn_number != _trigger_last_turn:
		_trigger_last_turn = turn_manager.turn_number
		_trigger_fire_counts_this_turn.clear()
	var all_permanents := battlefield_lands + battlefield_non_lands
	var src_valid := source_card != null and is_instance_valid(source_card)
	var src_type := MagicRules.get_card_type_line(source_card.card_data).to_lower() if src_valid else ""
	var src_owner := get_card_owner_id(source_card) if src_valid else -1
	if event_name == "CAST" and src_valid and src_owner > 0:
		var sid := source_card.get_instance_id()
		if not _counted_cast_spell_ids.has(sid):
			_counted_cast_spell_ids[sid] = true
			spells_cast_by_player_this_turn[src_owner] = int(spells_cast_by_player_this_turn.get(src_owner, 0)) + 1
			if not ("creature" in src_type):
				noncreature_spells_cast_by_player_this_turn[src_owner] = int(noncreature_spells_cast_by_player_this_turn.get(src_owner, 0)) + 1

	var collected_by_pid: Dictionary = {1: [], 2: [], 3: [], 4: []}
	for perm in all_permanents:
		if not is_instance_valid(perm) or not perm.has_method("get_triggered_abilities"): continue
		if "abilities_removed" in perm and bool(perm.abilities_removed): continue
		var perm_name := str(perm.card_data.get("name", "")).to_lower()
		var perm_owner := get_card_owner_id(perm)
		if event_name == "CAST" and src_valid and src_owner == perm_owner and not ("creature" in src_type):
			var p_ol_pw := str(MagicRules.get_card_attribute(perm.card_data, "oracle_text", "")).to_lower()
			if (perm.has_method("has_keyword") and bool(perm.has_keyword("prowess"))) or ("prowess" in p_ol_pw):
				perm.temp_power_modifier += 1
				perm.temp_toughness_modifier += 1
				perm.refresh_visual_status()

		var perm_trigs: Array = perm.get_triggered_abilities().duplicate()
		if perm.has_meta("is_commander") and bool(perm.get_meta("is_commander")) and MagicRules.is_creature(perm.card_data, 0, perm):
			for bg in all_permanents:
				if is_instance_valid(bg) and bg != perm and get_card_owner_id(bg) == perm_owner and "parsed_abilities" in bg:
					for gca in bg.parsed_abilities.get("granted_commander_abilities", []):
						for g_tr in gca.get("triggered_abilities", []):
							perm_trigs.append(g_tr)
		var cur_perm_cl: int = int(perm.get("class_level")) if ("class_level" in perm) else 1
		for trig in perm_trigs:
			if int(trig.get("required_class_level", 1)) > cur_perm_cl:
				continue
			var event_raw: String = str(trig.get("trigger_event_raw", "")).to_lower()
			var matched := false
			var def_tgt: Variant = null

			if event_name == "ETB" and src_valid and ("enters the battlefield" in event_raw or "enters" in event_raw or " enter" in event_raw or event_raw.ends_with("enter")):
				if "enters tapped" in event_raw or "enters with" in event_raw: continue
				if "enters untapped" in event_raw and bool(source_card.is_tapped): continue
				var face_name := perm_name.split(" // ")[0].strip_edges()
				var short_name := face_name.split(",")[0].strip_edges() if "," in face_name else face_name
				var has_self_name: bool = (not face_name.is_empty() and face_name in event_raw) or (short_name.length() >= 3 and (("when " + short_name + " ") in event_raw or ("whenever " + short_name + " ") in event_raw or (" " + short_name + " enters") in event_raw))
				var is_self: bool = ("this " in event_raw or "~" in event_raw or has_self_name) and not ("another" in event_raw)
				if is_self:
					if perm == source_card: matched = true
				elif not ("another" in event_raw and perm == source_card):
					if "you control" in event_raw and src_owner != perm_owner: continue
					if "an opponent controls" in event_raw and src_owner == perm_owner: continue
					if not MagicRules.matches_event_type_filter(event_raw, source_card): continue
					matched = true
					if "it connives" in str(trig.get("effect_raw", "")).to_lower() or "have it connive" in str(trig.get("effect_raw", "")).to_lower():
						def_tgt = source_card
			elif event_name == "DIE" and src_valid and ("dies" in event_raw or "put into a graveyard" in event_raw):
				if source_card == perm and not ("another" in event_raw):
					matched = true
				elif ("another" in event_raw and source_card != perm) or ("a creature" in event_raw) or ("a " in event_raw):
					if MagicRules.matches_event_type_filter(event_raw, source_card):
						matched = true
			elif event_name == "DRAW_STEP" and "beginning of" in event_raw and "draw step" in event_raw:
				if "your draw step" in event_raw and perm_owner != turn_manager.active_player_id: continue
				if ("each opponent's draw step" in event_raw or "an opponent's draw step" in event_raw) and perm_owner == turn_manager.active_player_id: continue
				var eff_ds := str(trig.get("effect_raw", "")).to_lower()
				if "is untapped" in eff_ds and bool(perm.is_tapped): continue
				def_tgt = turn_manager.active_player_id
				matched = true
			elif event_name == "TRANSFORM" and src_valid and "transforms" in event_raw:
				if perm == source_card and ("this " in event_raw or "~" in event_raw or perm_name in event_raw):
					matched = true
				elif ("a creature transforms" in event_raw or "permanent you control transforms" in event_raw) and (src_owner == perm_owner or not ("you control" in event_raw)):
					matched = true
			elif event_name == "UPKEEP" and "beginning of" in event_raw and "upkeep" in event_raw:
				if "your upkeep" in event_raw and perm_owner != turn_manager.active_player_id: continue
				if ("each opponent's upkeep" in event_raw or "an opponent's upkeep" in event_raw) and perm_owner == turn_manager.active_player_id: continue
				matched = true
			elif event_name == "COUNTER_ADDED" and src_valid and ("counter is put on" in event_raw or "counters are put on" in event_raw):
				if perm == source_card and ("this " in event_raw or "~" in event_raw or perm_name in event_raw):
					var added_t := str(get_meta("last_counter_added_type")) if has_meta("last_counter_added_type") else ""
					var prev_t := int(get_meta("last_counter_added_prev")) if has_meta("last_counter_added_prev") else 0
					var new_t := int(get_meta("last_counter_added_total")) if has_meta("last_counter_added_total") else 0
					if added_t.is_empty() or (added_t in event_raw):
						var ord_map := {"first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6, "seventh": 7, "eighth": 8, "ninth": 9, "tenth": 10}
						var req_ord := -1
						for ok in ord_map.keys():
							if ok in event_raw:
								req_ord = int(ord_map[ok]); break
						if req_ord > 0:
							if prev_t < req_ord and new_t >= req_ord:
								matched = true
						elif new_t > prev_t:
							matched = true
			elif event_name == "FACE_UP" and src_valid and ("turned face up" in event_raw or "turns face up" in event_raw):
				if ("this " in event_raw or "~" in event_raw) and perm == source_card:
					matched = true
				elif ("permanent you control" in event_raw or "creature you control" in event_raw) and src_owner == perm_owner:
					matched = true
			elif event_name == "MUTATE" and src_valid and perm == source_card and "mutates" in event_raw:
				matched = true
			elif event_name == "TRIBUTE_NOT_PAID" and src_valid and perm == source_card and "tribute wasn't paid" in event_raw:
				matched = true
			elif event_name == "COMBAT_BEGIN" and "beginning of" in event_raw and "combat" in event_raw:
				if ("on your turn" in event_raw or "your combat" in event_raw) and perm_owner != turn_manager.active_player_id: continue
				if "opponent" in event_raw and perm_owner == turn_manager.active_player_id: continue
				var eff_cb := str(trig.get("effect_raw", "")).to_lower()
				var req_cnt := OracleParser.count_required_targets(eff_cb)
				if req_cnt > 0:
					var req_str := str(trig.get("target_requirement", ""))
					if req_str.is_empty(): req_str = OracleParser.extract_target_requirement(eff_cb)
					if not req_str.is_empty() and MagicRules.count_legal_targets(req_str, perm_owner, self, perm) < req_cnt:
						continue
				matched = true
			elif event_name == "END_STEP" and "beginning of" in event_raw and "end step" in event_raw:
				if "your end step" in event_raw and perm_owner != turn_manager.active_player_id: continue
				matched = true
			elif event_name == "BECOMES_TAPPED" and src_valid and "becomes tapped" in event_raw:
				var eq_match: bool = ("equipped creature" in event_raw or "enchanted creature" in event_raw) and ("attached_to" in perm and perm.attached_to == source_card)
				var self_match: bool = ("this " in event_raw or "~" in event_raw) and perm == source_card
				var ctrl_match: bool = ("creature you control" in event_raw and src_owner == perm_owner and "creature" in src_type)
				if eq_match or self_match or ctrl_match:
					matched = true
			elif (event_name == "ATTACK" and src_valid and "attacks" in event_raw) or (event_name == "BLOCK" and src_valid and "blocks" in event_raw):
				var is_ctrl_trigger: bool = ("creature you control" in event_raw and src_owner == perm_owner)
				if perm == source_card or is_ctrl_trigger:
					var eff_l: String = str(trig.get("effect_raw", "")).to_lower()
					def_tgt = source_card if (not ("target" in eff_l)) else null
					matched = true
			elif event_name == "COMBAT_DAMAGE_PLAYER" and src_valid and "combat damage" in event_raw and "player" in event_raw:
				if perm == source_card or ("creature you control deals combat damage" in event_raw and src_owner == perm_owner):
					matched = true
			elif event_name == "CAST" and src_valid:
				var cast_subj_ok := false
				if "you cast" in event_raw:
					cast_subj_ok = (src_owner == perm_owner)
				elif "an opponent casts" in event_raw or "opponent casts" in event_raw or "another player casts" in event_raw:
					cast_subj_ok = (src_owner != perm_owner)
				elif "a player casts" in event_raw:
					cast_subj_ok = (src_owner > 0)
				if cast_subj_ok:
					if "instant or sorcery" in event_raw and not ("instant" in src_type or "sorcery" in src_type): continue
					if "creature spell" in event_raw and not ("noncreature" in event_raw) and not ("creature" in src_type): continue
					if "noncreature" in event_raw and ("creature" in src_type): continue
					if "planeswalker spell" in event_raw and not ("planeswalker" in src_type): continue
					if "artifact spell" in event_raw and not ("artifact" in src_type): continue
					if "enchantment spell" in event_raw and not ("enchantment" in src_type): continue
					if "instant spell" in event_raw and not ("instant" in src_type): continue
					if "sorcery spell" in event_raw and not ("sorcery" in src_type): continue
					if "historic" in event_raw and not ("legendary" in src_type or "artifact" in src_type or "saga" in src_type): continue
					if "first " in event_raw and "spell" in event_raw:
						var cast_cnt: int = int(noncreature_spells_cast_by_player_this_turn.get(src_owner, 0)) if ("noncreature" in event_raw) else int(spells_cast_by_player_this_turn.get(src_owner, 0))
						if cast_cnt != 1: continue
					elif "second " in event_raw and "spell" in event_raw:
						var cast_cnt2: int = int(noncreature_spells_cast_by_player_this_turn.get(src_owner, 0)) if ("noncreature" in event_raw) else int(spells_cast_by_player_this_turn.get(src_owner, 0))
						if cast_cnt2 != 2: continue
					var eff_cast_l := str(trig.get("effect_raw", "")).to_lower()
					if "its controller" in eff_cast_l or "that spell" in eff_cast_l:
						def_tgt = source_card
					elif "that player" in eff_cast_l:
						def_tgt = src_owner
					matched = true
			elif event_name == "DRAW":
				var draw_pid: int = event_player_id if event_player_id > 0 else turn_manager.active_player_id
				var draw_eff_l := str(trig.get("effect_raw", "")).to_lower()
				var draw_chk := event_raw + " " + draw_eff_l
				if "draw a card" in event_raw or "draws a card" in event_raw or "draws their second card" in event_raw or "draw your second card" in event_raw or "draws their " in event_raw:
					if "you draw" in event_raw and draw_pid != perm_owner: continue
					if "an opponent draws" in event_raw and draw_pid == perm_owner: continue
					if "except the first one" in draw_chk or "except the first card" in draw_chk or "other than the first card" in draw_chk:
						var is_first_ds: bool = (turn_manager.current_turn_phase == TurnManager.TurnPhase.DRAW_STEP and turn_manager.active_player_id == draw_pid and int(draw_step_draws_this_turn_by_player.get(draw_pid, 0)) <= 1)
						if is_first_ds: continue
					if "second card" in event_raw:
						if int(draws_this_turn_by_player.get(draw_pid, 0)) != 2: continue
					def_tgt = draw_pid if not ("target" in draw_eff_l) else null
					matched = true
			elif event_name == "LEAVES" and src_valid and ("leaves the battlefield" in event_raw or "leave the battlefield" in event_raw):
				if ("this " in event_raw or "~" in event_raw or perm_name in event_raw):
					if perm == source_card: matched = true
				elif ("creature you control" in event_raw and src_owner == perm_owner and "creature" in src_type) or ("permanent you control" in event_raw and src_owner == perm_owner):
					matched = true
			elif event_name == "LIFE_GAIN" and ("gain life" in event_raw or "gains life" in event_raw):
				var lg_pid: int = event_player_id if event_player_id > 0 else perm_owner
				if "you gain life" in event_raw and lg_pid != perm_owner: continue
				if "an opponent gains life" in event_raw and lg_pid == perm_owner: continue
				matched = true
			elif event_name == "LIFE_LOSS" and ("lose life" in event_raw or "loses life" in event_raw):
				var ll_pid: int = event_player_id if event_player_id > 0 else perm_owner
				if "you lose life" in event_raw and ll_pid != perm_owner: continue
				if "an opponent loses life" in event_raw and ll_pid == perm_owner: continue
				matched = true
			elif event_name == "SACRIFICE" and ("sacrifice" in event_raw):
				if "you sacrifice" in event_raw and src_valid and src_owner != perm_owner: continue
				matched = true
			elif event_name == "DISCARD" and ("discard" in event_raw):
				var dc_pid: int = event_player_id if event_player_id > 0 else perm_owner
				if "you discard" in event_raw and dc_pid != perm_owner: continue
				if "an opponent discards" in event_raw and dc_pid == perm_owner: continue
				if src_valid:
					if "land card" in event_raw and not ("nonland" in event_raw) and not MagicRules.is_land(source_card.card_data): continue
					if "nonland card" in event_raw and MagicRules.is_land(source_card.card_data): continue
					if "creature card" in event_raw and not ("noncreature" in event_raw) and not MagicRules.is_creature(source_card.card_data): continue
					if "noncreature, nonland" in event_raw and (MagicRules.is_creature(source_card.card_data) or MagicRules.is_land(source_card.card_data)): continue
				matched = true
				if src_valid: def_tgt = source_card
			elif event_name == "CONNIVE" and src_valid and ("connives" in event_raw):
				var face_n_c := perm_name.split(" // ")[0].strip_edges()
				var short_n_c := face_n_c.split(",")[0].strip_edges() if "," in face_n_c else face_n_c
				var self_conn := ("this creature connives" in event_raw or "~ connives" in event_raw or (not face_n_c.is_empty() and (face_n_c + " connives") in event_raw) or (short_n_c.length() >= 3 and (short_n_c + " connives") in event_raw))
				if self_conn:
					if perm == source_card: matched = true
				elif "villain you control" in event_raw:
					if src_owner == perm_owner and "villain" in src_type: matched = true
				elif "another creature you control" in event_raw:
					if src_owner == perm_owner and perm != source_card: matched = true
				elif "creature you control" in event_raw:
					if src_owner == perm_owner: matched = true
				elif "a creature connives" in event_raw:
					matched = true
			elif event_name == "EXPLOIT" and src_valid and "exploits" in event_raw:
				if perm == source_card or ("creature you control" in event_raw and src_owner == perm_owner):
					matched = true
			elif event_name == "MONSTROUS" and src_valid and "becomes monstrous" in event_raw:
				if perm == source_card or ("creature you control" in event_raw and src_owner == perm_owner):
					matched = true
			elif event_name == "TARGETED" and src_valid and ("becomes the target" in event_raw):
				if perm == source_card or ("creature you control" in event_raw and src_owner == perm_owner and "creature" in src_type):
					matched = true
			elif event_name == "CLASS_LEVEL_UP" and src_valid and "becomes level " in event_raw:
				if perm == source_card:
					var cl_rx := MagicRules.rx("becomes level\\s+(\\d+)")
					var cl_m := cl_rx.search(event_raw)
					if cl_m and cur_perm_cl == cl_m.get_string(1).to_int():
						matched = true

			if matched and ", if " in event_raw:
				var if_pos := event_raw.find(", if ")
				var iif_cond := event_raw.substr(if_pos + 5).strip_edges()
				if not iif_cond.is_empty() and not AbilityResolver.evaluate_condition(iif_cond, perm, self, perm_owner):
					matched = false

			if matched:
				if event_name == "ETB" and src_valid and is_etb_trigger_suppressed(source_card, perm_owner):
					continue
				if event_name == "DIE" and src_valid and is_die_trigger_suppressed(source_card):
					continue
				var mult := 1
				if event_name == "ETB" and src_valid:
					mult = get_etb_trigger_multiplier(source_card, perm_owner)
				elif event_name == "DIE" and src_valid:
					mult = get_die_trigger_multiplier(source_card)
				var t_key := "%d|%s" % [perm.get_instance_id(), event_name]
				var t_cnt := int(_trigger_fire_counts_this_turn.get(t_key, 0))
				var trig_eff_l := str(trig.get("effect_raw", "")).to_lower()
				var max_per_turn := 1 if ("only once each turn" in event_raw or "only once each turn" in trig_eff_l) else 16
				if t_cnt >= max_per_turn:
					continue
				_trigger_fire_counts_this_turn[t_key] = t_cnt + 1
				for _m_i in range(mult):
					collected_by_pid[perm_owner].append({"perm": perm, "trig": trig, "def_tgt": def_tgt})

	# Push in APNAP order (Active Player first, then clockwise)
	var apnap_order: Array[int] = []
	var cur_p: int = turn_manager.active_player_id
	for _i in range(4):
		if not (cur_p in apnap_order): apnap_order.append(cur_p)
		cur_p = turn_manager.get_next_player_id(cur_p)

	var any_queued := false
	for pid_chk in apnap_order:
		if not (collected_by_pid.get(pid_chk, []) as Array).is_empty():
			any_queued = true
			break
	if any_queued and turn_manager:
		turn_manager.invalidate_auto_pass()
		turn_manager.priority_player_id = turn_manager.active_player_id
	for pid in apnap_order:
		var arr: Array = collected_by_pid.get(pid, [])
		if arr.is_empty(): continue
		if pid == local_player_id and arr.size() >= 2 and hud_manager and hud_manager.has_method("open_trigger_order_popup"):
			hud_manager.open_trigger_order_popup(arr, func(ordered_arr: Array):
				for item in ordered_arr:
					if is_instance_valid(item["perm"]):
						_push_ability_to_stack(item["perm"], item["trig"], "Triggered", item["def_tgt"])
			)
		else:
			for item in arr:
				_push_ability_to_stack(item["perm"], item["trig"], "Triggered", item["def_tgt"])

func _push_ability_to_stack(source_card: Node3D, ability_data: Dictionary, ability_type: String, default_target: Variant = null) -> void:
	var effect_raw: String = str(ability_data.get("effect_raw", ""))
	var ctrl_id: int = get_card_owner_id(source_card)
	var eff_l := effect_raw.to_lower()
	var req_cnt := OracleParser.count_required_targets(eff_l)
	var req := str(ability_data.get("target_requirement", "")).strip_edges()
	if req.is_empty() and "target " in eff_l:
		req = OracleParser.extract_target_requirement(eff_l)
		ability_data["target_requirement"] = req
	if ability_type == "Triggered" and ("target " in eff_l or req_cnt > 0):
		if req_cnt > 0 and not req.is_empty() and MagicRules.count_legal_targets(req, ctrl_id, self, source_card) < req_cnt:
			if hud_manager:
				hud_manager.show_toast("%s trigger has no legal targets — fizzled" % str(source_card.card_data.get("name", "Trigger")), Color(0.95, 0.65, 0.30, 1.0))
			return
		if ctrl_id == local_player_id:
			hud_manager.start_generic_targeting("SELECT TARGET (%s) — %s" % [req.to_upper() if not req.is_empty() else "ANY", str(source_card.card_data.get("name", "Card"))], func(chosen_target):
				_finalize_push_ability_to_stack(source_card, ability_data, ability_type, chosen_target)
			, req, source_card, effect_raw)
			return
		elif ai_controller:
			var ai_tgt = ai_controller.pick_ai_target(ctrl_id, req if not req.is_empty() else eff_l)
			if ai_tgt == null and req_cnt > 0:
				return
			_finalize_push_ability_to_stack(source_card, ability_data, ability_type, ai_tgt)
			return
	_finalize_push_ability_to_stack(source_card, ability_data, ability_type, default_target)

func _finalize_push_ability_to_stack(source_card: Node3D, ability_data: Dictionary, ability_type: String, target_ref: Variant) -> void:
	var stack_obj := StackObject.new()
	stack_obj.name = "%s [%s Ability]" % [source_card.card_data.get("name", "Card"), ability_type]
	stack_obj.effect_text = ability_data.get("effect_raw", "")
	stack_obj.source_card = source_card
	stack_obj.controller_id = get_card_owner_id(source_card)
	stack_obj.target_ref = target_ref
	stack_obj.target_requirement = str(ability_data.get("target_requirement", ""))
	var ev_raw_if := str(ability_data.get("trigger_event_raw", "")).to_lower()
	if ", if " in ev_raw_if:
		stack_obj.intervening_if_condition = ev_raw_if.substr(ev_raw_if.find(", if ") + 5).strip_edges()

	var eff_lower := stack_obj.effect_text.to_lower()
	if target_ref == null and "target" in eff_lower:
		var req := str(stack_obj.target_requirement)
		if stack_obj.controller_id != local_player_id:
			stack_obj.target_ref = ai_controller.pick_ai_target(stack_obj.controller_id, eff_lower)
		else:
			hud_manager.start_generic_targeting("TRIGGER TARGET (%s) — %s" % [req.to_upper() if not req.is_empty() else "ANY", stack_obj.name], func(chosen_tgt):
				stack_obj.target_ref = chosen_tgt
				active_stack.append(stack_obj)
				turn_manager.priority_passes_count = 0
				event_ledger.log_event(GameEventLedger.EventType.STACK_PUSHED, {"kind": "ability", "player_id": stack_obj.controller_id, "card_name": stack_obj.name, "effect_text": stack_obj.effect_text.strip_edges().replace("\n", " "), "target_desc": describe_target_for_log(stack_obj.target_ref)})
				zone_manager.update_zone_counters()
				EventBus.notify_stack(active_stack.size())
				sync_network_state()
			, req, source_card, stack_obj.effect_text)
			return
	active_stack.append(stack_obj)
	turn_manager.priority_passes_count = 0
	event_ledger.log_event(GameEventLedger.EventType.STACK_PUSHED, {"kind": "ability", "player_id": stack_obj.controller_id, "card_name": stack_obj.name, "effect_text": stack_obj.effect_text.strip_edges().replace("\n", " "), "target_desc": describe_target_for_log(stack_obj.target_ref)})
	zone_manager.update_zone_counters()
	EventBus.notify_stack(active_stack.size())
	sync_network_state()

func resolve_top_stack_card() -> void:
	if active_stack.is_empty(): return
	var stack_item = active_stack.pop_back()
	EventBus.notify_stack(active_stack.size())

	if stack_item is StackObject:
		var valid_src: Node3D = stack_item.source_card if is_instance_valid(stack_item.source_card) else null
		var tgt_req: String = str(stack_item.target_requirement)
		if stack_item.target_ref != null and stack_item.target_ref is Node3D:
			var st_tgt := stack_item.target_ref as Node3D
			if is_instance_valid(st_tgt) and "parsed_abilities" in st_tgt and not stack_item.has_meta("ward_paid"):
				var st_w: String = str(st_tgt.get_meta("granted_ward_cost")) if st_tgt.has_meta("granted_ward_cost") else str(st_tgt.parsed_abilities.get("ward_cost", ""))
				if not st_w.is_empty() and get_card_owner_id(st_tgt) != stack_item.controller_id:
					if stack_item.controller_id == local_player_id:
						hud_manager.open_choice_popup("WARD %s — PAY OR COUNTER" % st_w, ["Pay Ward (%s)" % st_w, "Decline (Counter Ability)"], func(w_idx: int):
							if w_idx == 0 and _can_pay_ward_cost(st_w, stack_item.controller_id):
								stack_item.set_meta("ward_paid", true)
								active_stack.append(stack_item)
								resolve_top_stack_card()
							else:
								EventBus.play_sfx("fizzle")
								event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": stack_item.name + " (Countered by Ward)"})
						)
						return
					elif not _can_pay_ward_cost(st_w, stack_item.controller_id):
						EventBus.play_sfx("fizzle")
						event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": stack_item.name + " (Countered by Ward)"})
						return
		if stack_item.target_ref is Array and not tgt_req.is_empty():
			var st_legal: Array = []
			for st_t in stack_item.target_ref:
				if st_t is Node3D and is_instance_valid(st_t) and MagicRules.is_legal_target(st_t, tgt_req, stack_item.controller_id, valid_src):
					st_legal.append(st_t)
				elif st_t is int and not is_player_eliminated(int(st_t)):
					st_legal.append(st_t)
			if st_legal.is_empty():
				EventBus.play_sfx("fizzle")
				event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": stack_item.name + " (Fizzled)"})
				run_state_based_actions()
				return
			stack_item.target_ref = st_legal
		elif stack_item.target_ref != null and stack_item.target_ref is Node3D and not tgt_req.is_empty():
			if not MagicRules.is_legal_target(stack_item.target_ref, tgt_req, stack_item.controller_id, valid_src):
				EventBus.play_sfx("fizzle")
				event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": stack_item.name + " (Fizzled)"})
				run_state_based_actions()
				return
		if not stack_item.intervening_if_condition.is_empty() and valid_src != null:
			if not AbilityResolver.evaluate_condition(stack_item.intervening_if_condition, valid_src, self, stack_item.controller_id):
				EventBus.play_sfx("fizzle")
				event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": stack_item.name + " (Condition False — Fizzled)"})
				run_state_based_actions()
				return
		AbilityResolver.execute_effect_text(stack_item.effect_text, valid_src, stack_item.target_ref, self, stack_item.controller_id)
		spawn_impact_vfx(valid_src.global_position if valid_src else Vector3(0.0, 0.25, 0.0), Color(0.45, 0.78, 1.0), 0.95)
		EventBus.play_sfx("resolve")
		event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"kind": "ability", "player_id": stack_item.controller_id, "card_name": stack_item.name, "effect_text": stack_item.effect_text.strip_edges().replace("\n", " "), "target_desc": describe_target_for_log(stack_item.target_ref)})
		run_state_based_actions()
		return

	var card_node: Node3D = stack_item
	if card_node.has_method("set_highlight"): card_node.set_highlight(false)

	var face_idx: int = int(card_node.get("active_face_index")) if "active_face_index" in card_node else 0
	var type_line := MagicRules.get_card_type_line(card_node.card_data, face_idx).to_lower()
	var oracle_text: String = str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_idx))
	var is_instant_or_sorcery := ("instant" in type_line or "sorcery" in type_line) and not ("creature" in type_line or "artifact" in type_line or "enchantment" in type_line or "planeswalker" in type_line or "battle" in type_line)

	var chosen_target: Variant = card_node.get_meta("chosen_target") if card_node.has_meta("chosen_target") else null
	var target_req: String = str(card_node.get_meta("target_requirement")) if card_node.has_meta("target_requirement") else ""

	if is_instant_or_sorcery:
		if chosen_target != null and chosen_target is Node3D:
			var tgt_n := chosen_target as Node3D
			if is_instance_valid(tgt_n) and "parsed_abilities" in tgt_n:
				var w_cost: String = str(tgt_n.get_meta("granted_ward_cost")) if tgt_n.has_meta("granted_ward_cost") else str(tgt_n.parsed_abilities.get("ward_cost", ""))
				var caster_id: int = get_card_owner_id(card_node)
				if not w_cost.is_empty() and get_card_owner_id(tgt_n) != caster_id and not card_node.has_meta("ward_paid"):
					if caster_id == local_player_id:
						hud_manager.open_choice_popup("WARD %s — PAY OR COUNTER" % w_cost, ["Pay Ward (%s)" % w_cost, "Decline (Counter Spell)"], func(w_idx: int):
							if w_idx == 0 and _can_pay_ward_cost(w_cost, caster_id):
								card_node.set_meta("ward_paid", true)
								active_stack.append(card_node)
								resolve_top_stack_card()
							else:
								zone_manager.move_to_graveyard(card_node)
								EventBus.play_sfx("fizzle")
								event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": card_node.card_data.get("name", "") + " (Countered by Ward)"})
						)
						return
					elif not _can_pay_ward_cost(w_cost, caster_id):
						zone_manager.move_to_graveyard(card_node)
						EventBus.play_sfx("fizzle")
						event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": card_node.card_data.get("name", "") + " (Countered by Ward)"})
						return
		if chosen_target is Array and not target_req.is_empty():
			var legal_tgts: Array = []
			var caster_pid := get_card_owner_id(card_node)
			for t_cand in chosen_target:
				if t_cand is Node3D and is_instance_valid(t_cand):
					if MagicRules.is_legal_target(t_cand, target_req, caster_pid, card_node):
						legal_tgts.append(t_cand)
				elif t_cand is int and not is_player_eliminated(int(t_cand)):
					legal_tgts.append(t_cand)
			if legal_tgts.is_empty():
				if card_node.has_meta("chosen_target"): card_node.remove_meta("chosen_target")
				if card_node.has_meta("target_requirement"): card_node.remove_meta("target_requirement")
				zone_manager.move_to_graveyard(card_node)
				EventBus.play_sfx("fizzle")
				event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": card_node.card_data.get("name", "") + " (Fizzled)"})
				run_state_based_actions()
				return
			chosen_target = legal_tgts
			card_node.set_meta("chosen_target", legal_tgts)
		elif chosen_target != null and chosen_target is Node3D and not target_req.is_empty():
			if not MagicRules.is_legal_target(chosen_target, target_req, get_card_owner_id(card_node), card_node):
				if card_node.has_meta("chosen_target"): card_node.remove_meta("chosen_target")
				if card_node.has_meta("target_requirement"): card_node.remove_meta("target_requirement")
				zone_manager.move_to_graveyard(card_node)
				EventBus.play_sfx("fizzle")
				event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": card_node.card_data.get("name", "") + " (Fizzled)"})
				run_state_based_actions()
				return
		var eff_text := str(card_node.get_meta("chosen_modal_text")) if card_node.has_meta("chosen_modal_text") else oracle_text
		if card_node.has_meta("chosen_modal_text"): card_node.remove_meta("chosen_modal_text")
		if card_node.has_meta("cast_overload") and bool(card_node.get_meta("cast_overload")):
			eff_text = OracleParser.apply_overload_text(eff_text)
		if card_node.has_meta("cast_cleave") and bool(card_node.get_meta("cast_cleave")):
			eff_text = OracleParser.apply_cleave_text(eff_text)
		if card_node.has_meta("chosen_x"):
			eff_text = OracleParser.substitute_x_in_text(eff_text, int(card_node.get_meta("chosen_x")))
			card_node.remove_meta("chosen_x")
		if bool(card_node.get("is_fused_cast")) and MagicRules.has_multiple_faces(card_node.card_data):
			var f0_text := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", 0))
			var f1_text := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", 1))
			AbilityResolver.execute_effect_text(f0_text, card_node, chosen_target, self, get_card_owner_id(card_node))
			AbilityResolver.execute_effect_text(f1_text, card_node, chosen_target, self, get_card_owner_id(card_node))
			card_node.is_fused_cast = false
		else:
			AbilityResolver.execute_effect_text(eff_text, card_node, chosen_target, self, get_card_owner_id(card_node))
		if card_node.has_meta("cast_awaken_n"):
			var awk_n_res: int = int(card_node.get_meta("cast_awaken_n"))
			card_node.remove_meta("cast_awaken_n")
			var awk_owner: int = get_card_owner_id(card_node)
			var awk_lands: Array[Node3D] = []
			for al in battlefield_lands:
				if is_instance_valid(al) and al.is_on_battlefield and get_card_controller_id(al) == awk_owner:
					awk_lands.append(al)
			if awk_n_res > 0 and not awk_lands.is_empty():
				var do_awk := func(tgt_v: Variant):
					if tgt_v is Node3D and is_instance_valid(tgt_v):
						var ln := tgt_v as Node3D
						ln.set_meta("base_pt_override", Vector2i(0, 0))
						if "type_overrides" in ln and not ("Creature" in ln.type_overrides): ln.type_overrides.append("Creature")
						if ln.has_method("grant_layer_keyword"): ln.grant_layer_keyword("haste")
						if ln.has_method("modify_counters"): ln.modify_counters(awk_n_res)
						zone_manager.update_battlefield_positions(true)
						run_state_based_actions()
				if awk_owner == local_player_id and hud_manager and hud_manager.has_method("start_generic_targeting"):
					hud_manager.start_generic_targeting("AWAKEN %d — TARGET LAND YOU CONTROL" % awk_n_res, do_awk, "land you control", card_node)
				else:
					do_awk.call(awk_lands[0])
		if card_node.has_meta("gift_promised") and bool(card_node.get_meta("gift_promised")):
			card_node.remove_meta("gift_promised")
			var g_owner: int = get_card_owner_id(card_node)
			var g_opp: int = -1
			for op_g in [1, 2, 3, 4]:
				if op_g != g_owner and not is_player_eliminated(op_g): g_opp = op_g; break
			if g_opp > 0:
				var g_type: String = str(card_node.parsed_abilities.get("gift_type", "")) if "parsed_abilities" in card_node else ""
				if "card" in g_type:
					if g_opp == local_player_id: draw_card()
					else: _draw_opponent_card(g_opp)
				elif "treasure" in g_type:
					AbilityResolver._handle_create_tokens("create a treasure token", self, g_opp)
				elif "food" in g_type:
					AbilityResolver._handle_create_tokens("create a food token", self, g_opp)
				elif "fish" in g_type:
					AbilityResolver._handle_create_tokens("create a tapped 1/1 blue fish creature token", self, g_opp)
		if card_node.has_meta("spliced_oracle_texts"):
			var sp_texts: Array = card_node.get_meta("spliced_oracle_texts")
			card_node.remove_meta("spliced_oracle_texts")
			for sp_t in sp_texts:
				AbilityResolver.execute_effect_text(str(sp_t), card_node, chosen_target, self, get_card_owner_id(card_node))
		if card_node.has_method("has_keyword") and bool(card_node.has_keyword("epic")) and not bool(card_node.get_meta("is_epic_copy", false)):
			var ep_owner: int = get_card_owner_id(card_node)
			player_epic_locked[ep_owner] = true
			if not epic_spells_by_player.has(ep_owner): epic_spells_by_player[ep_owner] = []
			(epic_spells_by_player[ep_owner] as Array).append({"card_data": card_node.card_data.duplicate(true), "target": chosen_target})
		if card_node.has_meta("chosen_target"): card_node.remove_meta("chosen_target")

		# Omen spells shuffle back into library; Adventure spells exile themselves "On an Adventure"
		if MagicRules.is_adventure(card_node.card_data) and face_idx == 1:
			card_node.active_face_index = 0
			if MagicRules.is_omen(card_node.card_data):
				card_node.is_on_adventure = false
				zone_manager.move_to_bottom_library(card_node)
				zone_manager.shuffle_library()
			else:
				card_node.is_on_adventure = true
				zone_manager.move_to_exile(card_node)
		elif card_node.has_meta("cast_via_flashback") and bool(card_node.get_meta("cast_via_flashback")):
			card_node.remove_meta("cast_via_flashback")
			card_node.active_face_index = 0
			zone_manager.move_to_exile(card_node)
		elif card_node.has_meta("cast_buyback") and bool(card_node.get_meta("cast_buyback")):
			card_node.remove_meta("cast_buyback")
			card_node.active_face_index = 0
			zone_manager.move_to_hand(card_node)
		elif bool(card_node.parsed_abilities.get("has_rebound", false)) and card_node.has_meta("cast_from_hand") and bool(card_node.get_meta("cast_from_hand")):
			card_node.remove_meta("cast_from_hand")
			card_node.set_meta("rebound_pending", true)
			card_node.active_face_index = 0
			zone_manager.move_to_exile(card_node)
		elif card_node.has_method("has_keyword") and bool(card_node.has_keyword("paradigm")):
			var pd_own: int = get_card_owner_id(card_node)
			var pd_nm: String = str(card_node.card_data.get("name", ""))
			if not paradigm_resolved_names.has(pd_own): paradigm_resolved_names[pd_own] = {}
			if not (paradigm_resolved_names[pd_own] as Dictionary).has(pd_nm):
				(paradigm_resolved_names[pd_own] as Dictionary)[pd_nm] = true
				if not paradigm_spells_by_player.has(pd_own): paradigm_spells_by_player[pd_own] = []
				(paradigm_spells_by_player[pd_own] as Array).append(card_node)
			card_node.active_face_index = 0
			zone_manager.move_to_exile(card_node)
		elif card_node.has_method("has_keyword") and bool(card_node.has_keyword("cipher")) and not bool(card_node.get_meta("is_cipher_copy", false)):
			card_node.active_face_index = 0
			_encode_cipher_spell(card_node)
		elif card_node.has_method("has_keyword") and bool(card_node.has_keyword("haunt")):
			card_node.active_face_index = 0
			_begin_haunt_exile(card_node)
		else:
			card_node.active_face_index = 0
			zone_manager.move_to_graveyard(card_node)
	else:
		card_node.is_on_adventure = false
		if card_node.has_meta("cast_mutate_target"):
			var mut_host_v: Variant = card_node.get_meta("cast_mutate_target")
			card_node.remove_meta("cast_mutate_target")
			if mut_host_v is Node3D and is_instance_valid(mut_host_v) and bool((mut_host_v as Node3D).get("is_on_battlefield")):
				var m_host := mut_host_v as Node3D
				var mut_ol: String = str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", face_idx))
				var mut_arr: Array = m_host.get_meta("mutated_oracle_texts") if m_host.has_meta("mutated_oracle_texts") else []
				mut_arr.append(mut_ol)
				m_host.set_meta("mutated_oracle_texts", mut_arr)
				var lk_mu: Array = m_host.get_meta("linked_exiled_cards") if m_host.has_meta("linked_exiled_cards") else []
				lk_mu.append(card_node)
				m_host.set_meta("linked_exiled_cards", lk_mu)
				card_node.set_meta("exiled_under_card", m_host)
				zone_manager.move_to_exile(card_node)
				zone_manager.update_battlefield_positions(true)
				m_host.set_meta("mutate_count", int(m_host.get_meta("mutate_count") if m_host.has_meta("mutate_count") else 0) + 1)
				check_and_queue_triggers("MUTATE", m_host)
				EventBus.play_sfx("resolve")
				run_state_based_actions()
				return
		if MagicRules.is_aura(card_node.card_data, face_idx) or (card_node.has_meta("cast_bestow") and bool(card_node.get_meta("cast_bestow")) and chosen_target is Node3D and is_instance_valid(chosen_target)):
			var enchant_req: String = str(card_node.parsed_abilities.get("enchant_target", "creature"))
			if not MagicRules.is_legal_target(chosen_target, enchant_req, get_card_owner_id(card_node), card_node):
				if card_node.has_meta("chosen_target"): card_node.remove_meta("chosen_target")
				zone_manager.move_to_graveyard(card_node)
				EventBus.play_sfx("fizzle")
				event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": card_node.card_data.get("name", "") + " (Aura Fizzled)"})
				run_state_based_actions()
				return
			zone_manager.attach_card_to_creature(card_node, chosen_target, false)
			if card_node.has_meta("chosen_target"): card_node.remove_meta("chosen_target")
			EventBus.notify_etb(card_node, "Stack")
			check_and_queue_triggers("ETB", card_node)
			EventBus.play_sfx("resolve")
			event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": card_node.card_data.get("name", "")})
			run_state_based_actions()
			return

		var global_trans := card_node.global_transform
		var l_anc: Node3D = player_stations[local_player_id]["lands_anchor"] if player_stations.has(local_player_id) else self
		card_node.reparent(l_anc, true)
		card_node.global_transform = global_trans
		card_node.is_on_battlefield = true
		var face_lower := oracle_text.to_lower()
		var etb_x_val := 0
		if card_node.has_meta("opal_palace_bonus_stacks"):
			var op_stacks: int = int(card_node.get_meta("opal_palace_bonus_stacks"))
			card_node.remove_meta("opal_palace_bonus_stacks")
			var cmd_casts_n: int = int(commander_cast_counts.get(card_node, 1))
			if op_stacks > 0 and cmd_casts_n > 0 and card_node.has_method("modify_counters"):
				card_node.modify_counters(op_stacks * cmd_casts_n)
		if card_node.has_meta("chosen_x"):
			var x_etb: int = int(card_node.get_meta("chosen_x"))
			etb_x_val = x_etb
			card_node.remove_meta("chosen_x")
			if x_etb > 0 and ("x +1/+1 counter" in face_lower or "ravenous" in face_lower) and card_node.has_method("modify_counters"):
				card_node.modify_counters(x_etb)
		var etb_pa: Dictionary = card_node.parsed_abilities if "parsed_abilities" in card_node else {}
		var etb_kw_n: Dictionary = etb_pa.get("kw_numbers", {})
		var etb_owner: int = get_card_owner_id(card_node)
		if turn_manager: card_node.set_meta("entered_turn", turn_manager.turn_number)
		if card_node.has_method("has_keyword") and bool(card_node.has_keyword("space sculptor")):
			var sectors: Array[String] = ["Alpha", "Beta", "Gamma"]
			for sc_c in battlefield_non_lands:
				if is_instance_valid(sc_c) and MagicRules.is_creature(sc_c.card_data, 0, sc_c) and not sc_c.has_meta("space_sector"):
					sc_c.set_meta("space_sector", sectors[randi() % 3])
			if MagicRules.is_creature(card_node.card_data, face_idx, card_node) and not card_node.has_meta("space_sector"):
				card_node.set_meta("space_sector", sectors[randi() % 3])
		elif MagicRules.is_creature(card_node.card_data, face_idx, card_node) and not card_node.has_meta("space_sector"):
			for ss_p in battlefield_non_lands:
				if is_instance_valid(ss_p) and ss_p.is_on_battlefield and ss_p.has_method("has_keyword") and bool(ss_p.has_keyword("space sculptor")):
					card_node.set_meta("space_sector", ["Alpha", "Beta", "Gamma"][randi() % 3])
					break
		if etb_x_val >= 5 and card_node.has_method("has_keyword") and bool(card_node.has_keyword("ravenous")):
			if etb_owner == local_player_id: draw_card()
			else: _draw_opponent_card(etb_owner)
		if card_node.has_method("has_keyword") and bool(card_node.has_keyword("sunburst")):
			var sb_cols: Array = card_node.get_meta("colors_spent_to_cast") if card_node.has_meta("colors_spent_to_cast") else []
			if card_node.has_meta("colors_spent_to_cast"): card_node.remove_meta("colors_spent_to_cast")
			if not sb_cols.is_empty():
				if MagicRules.is_creature(card_node.card_data, face_idx, card_node) and card_node.has_method("modify_counters"):
					card_node.modify_counters(sb_cols.size())
				elif card_node.has_method("modify_named_counter"):
					card_node.modify_named_counter("charge", sb_cols.size())
		var amp_n: int = int(etb_kw_n.get("amplify", 0))
		if amp_n > 0 and card_node.has_method("modify_counters"):
			var amp_tl: String = MagicRules.get_card_type_line(card_node.card_data, face_idx)
			var amp_subs: Array[String] = []
			if "—" in amp_tl:
				for st_w in amp_tl.split("—")[1].strip_edges().split(" ", false):
					amp_subs.append(st_w.strip_edges().to_lower())
			var amp_h_pool: Array = hand_cards if etb_owner == local_player_id else player_hands.get(etb_owner, [])
			var amp_matches := 0
			for hc_a in amp_h_pool:
				if not is_instance_valid(hc_a): continue
				var h_tl_a: String = MagicRules.get_card_type_line(hc_a.card_data).to_lower()
				for a_sub in amp_subs:
					if a_sub in h_tl_a:
						amp_matches += 1
						break
			if amp_matches > 0:
				if etb_owner == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
					var amp_ref := card_node
					var amp_tot: int = amp_matches * amp_n
					hud_manager.open_choice_popup("AMPLIFY %d" % amp_n, ["Reveal %d matching card(s) (+%d/+%d)" % [amp_matches, amp_tot, amp_tot], "Decline"], func(ai: int):
						if ai == 0 and is_instance_valid(amp_ref):
							amp_ref.modify_counters(amp_tot)
					)
				else:
					card_node.modify_counters(amp_matches * amp_n)
		var dev_n: int = int(etb_kw_n.get("devour", 0))
		if dev_n > 0 and card_node.has_method("modify_counters"):
			var dev_cands: Array[Node3D] = []
			for dc_p in battlefield_non_lands:
				if is_instance_valid(dc_p) and dc_p != card_node and dc_p.is_on_battlefield and get_card_controller_id(dc_p) == etb_owner and MagicRules.is_creature(dc_p.card_data, 0, dc_p):
					dev_cands.append(dc_p)
			if not dev_cands.is_empty():
				if etb_owner == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
					var dev_host := card_node
					var dv_o: Array[String] = []
					for dc2 in dev_cands: dv_o.append("Sacrifice %s" % str(dc2.card_data.get("name", "Creature")))
					if dev_cands.size() > 1: dv_o.append("Sacrifice All %d (+%d/+%d)" % [dev_cands.size(), dev_cands.size() * dev_n, dev_cands.size() * dev_n])
					dv_o.append("Decline")
					hud_manager.open_choice_popup("DEVOUR %d" % dev_n, dv_o, func(dvi: int):
						if not is_instance_valid(dev_host): return
						if dvi >= 0 and dvi < dev_cands.size() and is_instance_valid(dev_cands[dvi]):
							zone_manager.move_to_graveyard(dev_cands[dvi])
							dev_host.modify_counters(dev_n)
						elif dev_cands.size() > 1 and dvi == dev_cands.size():
							var s_cnt := 0
							for dc3 in dev_cands:
								if is_instance_valid(dc3): zone_manager.move_to_graveyard(dc3); s_cnt += 1
							if s_cnt > 0: dev_host.modify_counters(s_cnt * dev_n)
					)
				else:
					for dc_ai in dev_cands:
						if bool(dc_ai.get("is_token")):
							zone_manager.move_to_graveyard(dc_ai)
							card_node.modify_counters(dev_n)
							break
		var hw_n: int = int(etb_kw_n.get("hideaway", 0))
		if hw_n > 0:
			var hw_lib: Array = library_stack if etb_owner == local_player_id else player_libraries.get(etb_owner, [])
			var hw_top: Array[Node3D] = []
			for _hi in range(mini(hw_n, hw_lib.size())):
				var hc_t: Node3D = hw_lib.pop_back()
				if is_instance_valid(hc_t): hw_top.append(hc_t)
			if not hw_top.is_empty():
				var hw_host := card_node
				var pick_hw := func(chosen_hw: Node3D):
					for h_rest in hw_top:
						if h_rest == chosen_hw and is_instance_valid(hw_host):
							var lk_hw: Array = hw_host.get_meta("linked_exiled_cards") if hw_host.has_meta("linked_exiled_cards") else []
							lk_hw.append(h_rest)
							hw_host.set_meta("linked_exiled_cards", lk_hw)
							hw_host.set_meta("hideaway_linked", true)
							h_rest.set_meta("exiled_under_card", hw_host)
							zone_manager.move_to_exile(h_rest)
						elif is_instance_valid(h_rest):
							zone_manager.move_to_bottom_library(h_rest)
					zone_manager.update_battlefield_positions(true)
					zone_manager.update_zone_counters()
				if etb_owner == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
					var hwo: Array[String] = []
					for h_p in hw_top: hwo.append(str(h_p.card_data.get("name", "Card")))
					hud_manager.open_choice_popup("HIDEAWAY %d — EXILE ONE" % hw_n, hwo, func(hwi: int):
						if hwi >= 0 and hwi < hw_top.size(): pick_hw.call(hw_top[hwi])
					)
				else:
					pick_hw.call(hw_top[0])
		if MagicRules.is_creature(card_node.card_data, face_idx, card_node) and not card_node.has_meta("soulbond_partner"):
			var self_sb: bool = card_node.has_method("has_keyword") and bool(card_node.has_keyword("soulbond"))
			var sb_cands: Array[Node3D] = []
			for sb_p in battlefield_non_lands:
				if not is_instance_valid(sb_p) or sb_p == card_node or not sb_p.is_on_battlefield or get_card_controller_id(sb_p) != etb_owner: continue
				if not MagicRules.is_creature(sb_p.card_data, 0, sb_p) or sb_p.has_meta("soulbond_partner"): continue
				if self_sb or (sb_p.has_method("has_keyword") and bool(sb_p.has_keyword("soulbond"))):
					sb_cands.append(sb_p)
			if not sb_cands.is_empty():
				var sb_host := card_node
				var do_pair := func(partner_c: Node3D):
					if is_instance_valid(sb_host) and is_instance_valid(partner_c):
						sb_host.set_meta("soulbond_partner", partner_c)
						partner_c.set_meta("soulbond_partner", sb_host)
						run_state_based_actions()
				if etb_owner == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
					var sbo: Array[String] = []
					for sbc in sb_cands: sbo.append("Pair with %s" % str(sbc.card_data.get("name", "Creature")))
					sbo.append("Do Not Pair")
					hud_manager.open_choice_popup("SOULBOND — PAIR CREATURE", sbo, func(sbi: int):
						if sbi >= 0 and sbi < sb_cands.size(): do_pair.call(sb_cands[sbi])
					)
				else:
					do_pair.call(sb_cands[0])
		var champ_t: String = str(etb_pa.get("champion_type", ""))
		if not champ_t.is_empty():
			var champ_cands: Array[Node3D] = []
			for cc_p in battlefield_non_lands + battlefield_lands:
				if is_instance_valid(cc_p) and cc_p != card_node and cc_p.is_on_battlefield and get_card_controller_id(cc_p) == etb_owner and champ_t in MagicRules.get_card_type_line(cc_p.card_data).to_lower():
					champ_cands.append(cc_p)
			if champ_cands.is_empty():
				zone_manager.move_to_graveyard(card_node)
			else:
				var champ_host := card_node
				var do_champ := func(ex_c: Node3D):
					if is_instance_valid(champ_host) and is_instance_valid(ex_c):
						var lk_ch: Array = champ_host.get_meta("linked_exiled_cards") if champ_host.has_meta("linked_exiled_cards") else []
						lk_ch.append(ex_c)
						champ_host.set_meta("linked_exiled_cards", lk_ch)
						var ltb_ch: Array = champ_host.get_meta("ltb_return_cards") if champ_host.has_meta("ltb_return_cards") else []
						ltb_ch.append(ex_c)
						champ_host.set_meta("ltb_return_cards", ltb_ch)
						ex_c.set_meta("exiled_under_card", champ_host)
						zone_manager.move_to_exile(ex_c)
						zone_manager.update_battlefield_positions(true)
				if etb_owner == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
					var ch_o: Array[String] = []
					for cc2 in champ_cands: ch_o.append("Exile %s" % str(cc2.card_data.get("name", champ_t)))
					ch_o.append("Decline (Sacrifice %s)" % str(card_node.card_data.get("name", "Creature")))
					hud_manager.open_choice_popup("CHAMPION A %s" % champ_t.to_upper(), ch_o, func(chi: int):
						if chi >= 0 and chi < champ_cands.size(): do_champ.call(champ_cands[chi])
						elif is_instance_valid(champ_host): zone_manager.move_to_graveyard(champ_host)
					)
				else:
					do_champ.call(champ_cands[0])
		var trib_n: int = int(etb_kw_n.get("tribute", 0))
		if trib_n > 0:
			var trib_paid := false
			var opp_cands: Array[int] = []
			for op_t in [1, 2, 3, 4]:
				if op_t != etb_owner and not is_player_eliminated(op_t): opp_cands.append(op_t)
			if not opp_cands.is_empty():
				if etb_owner != local_player_id and not is_player_eliminated(local_player_id) and hud_manager and hud_manager.has_method("open_choice_popup"):
					var trib_ref := card_node
					hud_manager.open_choice_popup("TRIBUTE %d — %s" % [trib_n, str(card_node.card_data.get("name", "Creature")).to_upper()], ["Pay Tribute (+%d/+%d to it)" % [trib_n, trib_n], "Decline Tribute"], func(ti: int):
						if not is_instance_valid(trib_ref): return
						if ti == 0 and trib_ref.has_method("modify_counters"):
							trib_ref.modify_counters(trib_n)
							trib_ref.set_meta("tribute_paid", true)
						else:
							trib_ref.set_meta("tribute_paid", false)
							check_and_queue_triggers("TRIBUTE_NOT_PAID", trib_ref)
					)
				else:
					# Opponent AI pays tribute half the time or if creature is small
					var ai_pay: bool = int(card_node.dynamic_power) <= 3
					if ai_pay and card_node.has_method("modify_counters"):
						card_node.modify_counters(trib_n)
						card_node.set_meta("tribute_paid", true)
					else:
						card_node.set_meta("tribute_paid", false)
						check_and_queue_triggers("TRIBUTE_NOT_PAID", card_node)
		var bt_n: int = int(etb_kw_n.get("bloodthirst", 0))
		if bt_n > 0 and opponents_lost_life_this_turn and card_node.has_method("modify_counters"):
			card_node.modify_counters(bt_n)
		var mod_etb: int = int(etb_kw_n.get("modular", 0))
		if mod_etb > 0 and card_node.has_method("modify_counters"):
			card_node.modify_counters(mod_etb)
		var grf_etb: int = int(etb_kw_n.get("graft", 0))
		if grf_etb > 0 and card_node.has_method("modify_counters"):
			card_node.modify_counters(grf_etb)
		if card_node.has_method("has_keyword") and bool(card_node.has_keyword("riot")):
			if etb_owner == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
				var r_ref := card_node
				hud_manager.open_choice_popup("RIOT — " + str(card_node.card_data.get("name", "Creature")), ["+1/+1 Counter", "Haste"], func(r_i: int):
					if not is_instance_valid(r_ref): return
					if r_i == 0 and r_ref.has_method("modify_counters"): r_ref.modify_counters(1)
					else: r_ref.has_summoning_sickness = false
				)
			else:
				card_node.has_summoning_sickness = false
		if card_node.has_method("has_keyword") and bool(card_node.has_keyword("unleash")):
			if etb_owner == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
				var u_ref := card_node
				hud_manager.open_choice_popup("UNLEASH — " + str(card_node.card_data.get("name", "Creature")), ["Unleash (+1/+1 counter, can't block)", "Do Not Unleash"], func(u_i: int):
					if u_i == 0 and is_instance_valid(u_ref) and u_ref.has_method("modify_counters"): u_ref.modify_counters(1)
				)
		var fab_n: int = int(etb_kw_n.get("fabricate", 0))
		if fab_n > 0:
			if etb_owner == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
				var f_ref := card_node
				hud_manager.open_choice_popup("FABRICATE %d" % fab_n, ["Put %d +1/+1 counters" % fab_n, "Create %d 1/1 Servo tokens" % fab_n], func(f_i: int):
					if f_i == 0 and is_instance_valid(f_ref) and f_ref.has_method("modify_counters"): f_ref.modify_counters(fab_n)
					else: _spawn_new_token({"name": "Servo", "type_line": "Token Artifact Creature — Servo", "power": "1", "toughness": "1", "colors": []}, fab_n, etb_owner)
				)
			else:
				_spawn_new_token({"name": "Servo", "type_line": "Token Artifact Creature — Servo", "power": "1", "toughness": "1", "colors": []}, fab_n, etb_owner)
		for eq_kw in [["living weapon", "Germ", "0", "0", ["B"]], ["for mirrodin!", "Rebel", "2", "2", ["R"]], ["job select", "Hero", "1", "1", []]]:
			if card_node.has_method("has_keyword") and bool(card_node.has_keyword(eq_kw[0])):
				var eq_q := 't:token "%s" pow=%s tou=%s' % [eq_kw[1], eq_kw[2], eq_kw[3]]
				var eq_tok: Node3D = _spawn_single_token_instance({"name": eq_kw[1], "type_line": "Token Creature — " + eq_kw[1], "power": eq_kw[2], "toughness": eq_kw[3], "colors": eq_kw[4], "query": eq_q}, etb_owner)
				if is_instance_valid(eq_tok):
					zone_manager.attach_card_to_creature(card_node, eq_tok, false)
		_apply_etb_tapped_replacement(card_node, face_idx)
		_apply_etb_choice_replacements(card_node, face_idx)
		if MagicRules.is_planeswalker(card_node.card_data, face_idx) and card_node.has_method("modify_named_counter"):
			var start_loy: int = str(MagicRules.get_card_attribute(card_node.card_data, "loyalty", "0", face_idx)).to_int()
			if card_node.has_method("has_keyword") and bool(card_node.has_keyword("compleated")) and card_node.has_meta("phyrexian_life_paid_count"):
				start_loy = maxi(0, start_loy - 2 * int(card_node.get_meta("phyrexian_life_paid_count")))
				card_node.remove_meta("phyrexian_life_paid_count")
			if start_loy > 0:
				card_node.modify_named_counter("loyalty", start_loy)

		if "land" in type_line: battlefield_lands.append(card_node)
		elif card_node.get("attached_to") == null: battlefield_non_lands.append(card_node)
		if zone_manager and zone_manager.has_method("tag_etb_animation"):
			zone_manager.tag_etb_animation(card_node, "stack")
		if MagicRules.is_saga(card_node.card_data, face_idx) and card_node.has_method("modify_named_counter"):
			var saga_max_c: int = int(card_node.parsed_abilities.get("saga_max_chapter", 1)) if "parsed_abilities" in card_node else 1
			var has_ra: bool = (card_node.has_method("has_keyword") and bool(card_node.has_keyword("read ahead"))) or ("read ahead" in oracle_text.to_lower())
			if has_ra and saga_max_c > 1 and etb_owner == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
				var ra_opts: Array[String] = []
				for ch_i in range(1, saga_max_c + 1):
					ra_opts.append("Chapter %d" % ch_i)
				var ra_ref := card_node
				hud_manager.open_choice_popup("READ AHEAD — %s" % str(card_node.card_data.get("name", "Saga")).to_upper(), ra_opts, func(ra_idx: int):
					if not is_instance_valid(ra_ref): return
					var chosen_ch: int = clampi(ra_idx + 1, 1, saga_max_c)
					ra_ref.modify_named_counter("lore", chosen_ch)
					_trigger_saga_chapters(ra_ref, chosen_ch)
				)
			else:
				card_node.modify_named_counter("lore", 1)
				_trigger_saga_chapters(card_node, 1)

		var bk_n: int = int(etb_kw_n.get("backup", 0))
		if bk_n > 0:
			var bk_lines := oracle_text.split("\n")
			var below_lines: Array[String] = []
			var found_bk := false
			for bl in bk_lines:
				if found_bk:
					below_lines.append(bl)
				elif "backup" in bl.to_lower():
					found_bk = true
			var below_pa: Dictionary = OracleParser.parse_oracle_text("\n".join(below_lines)) if not below_lines.is_empty() else {}
			var bk_src_ref := card_node
			var apply_backup := func(bk_tgt: Variant):
				if not (bk_tgt is Node3D) or not is_instance_valid(bk_tgt): return
				var bt_node := bk_tgt as Node3D
				if bt_node.has_method("modify_counters"):
					bt_node.modify_counters(bk_n)
				if bt_node != bk_src_ref and not below_pa.is_empty():
					var kws_b: Array = below_pa.get("keywords", [])
					if not kws_b.is_empty():
						var cur_tk: Array = bt_node.get_meta("temp_granted_keywords") if bt_node.has_meta("temp_granted_keywords") else []
						for kw_b in kws_b:
							if not (str(kw_b) in cur_tk): cur_tk.append(str(kw_b))
						bt_node.set_meta("temp_granted_keywords", cur_tk)
					var act_b: Array = below_pa.get("activated_abilities", [])
					var trg_b: Array = below_pa.get("triggered_abilities", [])
					if not act_b.is_empty() or not trg_b.is_empty():
						var cur_tga: Dictionary = bt_node.get_meta("temp_granted_abilities") if bt_node.has_meta("temp_granted_abilities") else {"activated_abilities": [], "triggered_abilities": []}
						for ab_i in act_b: cur_tga["activated_abilities"].append(ab_i)
						for tr_i in trg_b: cur_tga["triggered_abilities"].append(tr_i)
						bt_node.set_meta("temp_granted_abilities", cur_tga)
				run_state_based_actions()
			if etb_owner == local_player_id and hud_manager and hud_manager.has_method("start_generic_targeting"):
				hud_manager.start_generic_targeting("BACKUP %d — TARGET CREATURE" % bk_n, apply_backup, "creature", card_node, "put %d +1/+1 counters on target creature" % bk_n)
			else:
				var ai_bk: Variant = ai_controller.pick_ai_target(etb_owner, "creature you control") if ai_controller else card_node
				apply_backup.call(ai_bk if ai_bk != null else card_node)

		if card_node.has_method("has_keyword") and bool(card_node.has_keyword("exploit")):
			var exp_ref := card_node
			var do_exploit_sac := func(sac_c: Variant):
				if sac_c is Node3D and is_instance_valid(sac_c):
					_on_card_to_graveyard(sac_c as Node3D)
					if is_instance_valid(exp_ref):
						exp_ref.set_meta("exploited_creature", true)
						check_and_queue_triggers("EXPLOIT", exp_ref, etb_owner)
			if etb_owner == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
				var has_creat_to_sac := false
				for sc_c in battlefield_non_lands:
					if is_instance_valid(sc_c) and get_card_controller_id(sc_c) == etb_owner and MagicRules.is_creature(sc_c.card_data, 0, sc_c):
						has_creat_to_sac = true; break
				if has_creat_to_sac:
					hud_manager.open_choice_popup("EXPLOIT — " + str(card_node.card_data.get("name", "Creature")), ["Sacrifice a Creature", "Decline"], func(ei: int):
						if ei == 0:
							hud_manager.start_generic_targeting("EXPLOIT — SACRIFICE A CREATURE", do_exploit_sac, "creature you control", exp_ref, "sacrifice")
					)
			elif ai_controller:
				for sc_c in battlefield_non_lands:
					if is_instance_valid(sc_c) and sc_c != card_node and get_card_controller_id(sc_c) == etb_owner and MagicRules.is_creature(sc_c.card_data, 0, sc_c) and bool(sc_c.get("is_token")):
						do_exploit_sac.call(sc_c); break

		if MagicRules.is_room(card_node.card_data):
			card_node.unlocked_rooms = [face_idx]
			AbilityResolver.execute_effect_text(oracle_text, card_node, null, self)

		if "enters as a copy of" in face_lower or "enters the battlefield as a copy of" in face_lower:
			var p_owner := get_card_owner_id(card_node)
			if p_owner != local_player_id:
				var best_c = ai_controller.pick_ai_target(p_owner, "creature")
				if best_c is Node3D and is_instance_valid(best_c):
					card_node.set_meta("copy_of_card_data", best_c.card_data.duplicate(true))
			else:
				hud_manager.start_generic_targeting("CHOOSE CREATURE TO COPY", func(copy_tgt):
					if copy_tgt is Node3D and is_instance_valid(copy_tgt):
						card_node.set_meta("copy_of_card_data", copy_tgt.card_data.duplicate(true))
						run_state_based_actions()
				, "creature", card_node)

		if card_node.has_meta("cast_prototype") and bool(card_node.get_meta("cast_prototype")):
			var proto_pt := str(card_node.parsed_abilities.get("prototype_pt", ""))
			var pts := proto_pt.split("/")
			if pts.size() >= 2:
				card_node.set_meta("base_pt_override", Vector2i(pts[0].to_int(), pts[1].to_int()))
				if card_node.has_method("refresh_visual_status"): card_node.refresh_visual_status()
		if card_node.has_meta("cast_impending") and bool(card_node.get_meta("cast_impending")):
			var imp_n := int(card_node.parsed_abilities.get("impending_count", 0))
			if imp_n > 0 and card_node.has_method("modify_named_counter"):
				card_node.modify_named_counter("time", imp_n)
		if not str(card_node.parsed_abilities.get("echo_cost", "")).is_empty():
			card_node.set_meta("echo_pending", true)
		var van_n := int(card_node.parsed_abilities.get("vanishing_count", 0))
		if van_n > 0 and card_node.has_method("modify_named_counter"):
			card_node.modify_named_counter("time", van_n)
		var fad_n := int(card_node.parsed_abilities.get("fading_count", 0))
		if fad_n > 0 and card_node.has_method("modify_named_counter"):
			card_node.modify_named_counter("fade", fad_n)

		EventBus.notify_etb(card_node, "Stack")
		# Evolve (CR 702.100)
		if MagicRules.is_creature(card_node.card_data, face_idx, card_node):
			var ev_owner := get_card_owner_id(card_node)
			var new_p := int(card_node.dynamic_power)
			var new_t := int(card_node.dynamic_toughness)
			for ec in battlefield_non_lands:
				if is_instance_valid(ec) and ec != card_node and get_card_controller_id(ec) == ev_owner and ec.has_method("has_keyword") and bool(ec.has_keyword("evolve")):
					if new_p > int(ec.dynamic_power) or new_t > int(ec.dynamic_toughness):
						if ec.has_method("modify_counters"): ec.modify_counters(1)
		check_and_queue_triggers("ETB", card_node)
		var perm_ctrl_id: int = get_card_owner_id(card_node)
		var sq_cnt: int = int(card_node.get_meta("squad_count")) if card_node.has_meta("squad_count") else 0
		if sq_cnt > 0:
			card_node.remove_meta("squad_count")
			for _sq in range(sq_cnt):
				spawn_token_copy(card_node)
		if card_node.has_meta("cast_offspring") and bool(card_node.get_meta("cast_offspring")):
			card_node.remove_meta("cast_offspring")
			var off_data: Dictionary = card_node.card_data.duplicate(true)
			off_data["power"] = "1"; off_data["toughness"] = "1"
			_spawn_new_token(off_data, 1, perm_ctrl_id)
		if card_node.has_meta("cast_dash") and bool(card_node.get_meta("cast_dash")):
			card_node.remove_meta("cast_dash")
			card_node.has_summoning_sickness = false
			if turn_manager and "delayed_triggers" in turn_manager:
				var dash_ref := card_node
				turn_manager.delayed_triggers.append({"phase": TurnManager.TurnPhase.END, "owner_id": perm_ctrl_id, "callback": func():
					if is_instance_valid(dash_ref) and dash_ref.is_on_battlefield:
						zone_manager.move_to_hand(dash_ref)
				})
		if card_node.has_meta("cast_blitz") and bool(card_node.get_meta("cast_blitz")):
			card_node.remove_meta("cast_blitz")
			card_node.has_summoning_sickness = false
			card_node.set_meta("blitz_draw_on_death", true)
			if turn_manager and "delayed_triggers" in turn_manager:
				var blitz_ref := card_node
				turn_manager.delayed_triggers.append({"phase": TurnManager.TurnPhase.END, "owner_id": perm_ctrl_id, "callback": func():
					if is_instance_valid(blitz_ref) and blitz_ref.is_on_battlefield:
						zone_manager.move_to_graveyard(blitz_ref)
				})
		if card_node.has_meta("cast_warp") and bool(card_node.get_meta("cast_warp")):
			card_node.remove_meta("cast_warp")
			if turn_manager and "delayed_triggers" in turn_manager:
				var warp_ref := card_node
				var warp_turn := turn_manager.turn_number
				turn_manager.delayed_triggers.append({"phase": TurnManager.TurnPhase.END, "owner_id": perm_ctrl_id, "callback": func():
					if is_instance_valid(warp_ref) and warp_ref.is_on_battlefield:
						warp_ref.set_meta("warped_playable", true)
						warp_ref.set_meta("warped_turn", warp_turn)
						zone_manager.move_to_exile(warp_ref)
				})
		if card_node.has_meta("cast_sneak") and bool(card_node.get_meta("cast_sneak")):
			card_node.remove_meta("cast_sneak")
			var s_def_pid: int = int(card_node.get_meta("sneak_def_pid")) if card_node.has_meta("sneak_def_pid") else 0
			if card_node.has_meta("sneak_def_pid"): card_node.remove_meta("sneak_def_pid")
			if s_def_pid > 0 and MagicRules.is_creature(card_node.card_data, face_idx, card_node):
				card_node.has_summoning_sickness = false
				card_node.is_tapped = true
				card_node.rotation_degrees.y = -90.0
				card_node.set("is_attacking", true)
				card_node.set("attacking_target_player_id", s_def_pid)
				if card_node.has_method("set_combat_status"): card_node.set_combat_status("ATK -> P%d" % s_def_pid)
				card_node.refresh_visual_status()
		if card_node.has_method("has_keyword") and bool(card_node.has_keyword("start your engines!")):
			var cur_spd: int = int(player_counters.get(perm_ctrl_id, {}).get("speed", 0))
			if cur_spd == 0:
				modify_player_counter(perm_ctrl_id, "speed", 1)
		if card_node.has_meta("cast_evoke") and bool(card_node.get_meta("cast_evoke")):
			card_node.remove_meta("cast_evoke")
			zone_manager.move_to_graveyard(card_node)
		zone_manager.update_battlefield_positions(true)

	EventBus.play_sfx("resolve")
	sync_network_state()
	event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": card_node.card_data.get("name", "")})
	run_state_based_actions()

# --- INPUT & INTERACTION ---

var _controller_held_hand_card: Node3D = null
var _controller_hand_reordered: bool = false

func _reorder_hand_card(card_node: Node3D, dir: int) -> void:
	if not is_instance_valid(card_node) or not (card_node in hand_cards): return
	var idx := hand_cards.find(card_node)
	var new_idx := clampi(idx + dir, 0, hand_cards.size() - 1)
	if new_idx == idx: return
	hand_cards.remove_at(idx)
	hand_cards.insert(new_idx, card_node)
	zone_manager.update_hand_positions(true)
	EventBus.play_sfx("draw")

func is_etb_trigger_suppressed(entering_card: Node3D, perm_owner: int) -> bool:
	if RulesReplacementAndStatic.are_etb_triggers_suppressed(entering_card, self): return true
	if not is_instance_valid(entering_card): return false
	var is_creat := MagicRules.is_creature(entering_card.card_data)
	var is_art := "artifact" in MagicRules.get_card_type_line(entering_card.card_data).to_lower()
	for p in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		var ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if "don't cause abilities to trigger" in ol or "do not cause abilities to trigger" in ol:
			if "opponents control" in ol and perm_owner == get_card_controller_id(p): continue
			if "permanents entering" in ol: return true
			if is_creat and ("creatures entering" in ol or "creature entering" in ol): return true
			if is_art and "artifacts" in ol and "entering" in ol: return true
	return false

func get_etb_trigger_multiplier(entering_card: Node3D, perm_owner: int) -> int:
	var mult := 1
	var is_creat := MagicRules.is_creature(entering_card.card_data)
	var is_art := "artifact" in MagicRules.get_card_type_line(entering_card.card_data).to_lower()
	for p in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if get_card_controller_id(p) != perm_owner: continue
		var ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if "triggers an additional time" in ol and "entering" in ol:
			if "permanent" in ol or (is_creat and "creature" in ol) or (is_art and "artifact" in ol):
				mult += 1
	return mult

func is_die_trigger_suppressed(dying_card: Node3D) -> bool:
	if not is_instance_valid(dying_card): return false
	var is_creat := MagicRules.is_creature(dying_card.card_data)
	for p in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		var ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if "dying don't cause abilities to trigger" in ol and is_creat:
			return true
	return false

func get_die_trigger_multiplier(dying_card: Node3D) -> int:
	var mult := 1
	var is_creat := MagicRules.is_creature(dying_card.card_data)
	for p in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		var ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if "creature dying" in ol and "triggers an additional time" in ol and is_creat:
			mult += 1
	return mult

func is_activated_ability_suppressed(card_node: Node3D) -> bool:
	if not is_instance_valid(card_node) or not card_node.is_on_battlefield: return false
	var tl := MagicRules.get_card_type_line(card_node.card_data).to_lower()
	var is_art := "artifact" in tl
	var is_creat := MagicRules.is_creature(card_node.card_data, 0, card_node)
	var atts: Variant = card_node.get("attachments")
	if atts is Array:
		for att in atts:
			if is_instance_valid(att):
				var att_ol := str(MagicRules.get_card_attribute(att.card_data, "oracle_text", "")).to_lower()
				if "activated abilities can't be activated" in att_ol or "activated abilities of enchanted creature can't be activated" in att_ol:
					return true
	for p in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		var ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if "activated abilities of artifacts can't be activated" in ol and is_art: return true
		if "activated abilities of creatures can't be activated" in ol and is_creat: return true
	return false

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and not event.pressed and event.button_index == JOY_BUTTON_A:
		if _controller_held_hand_card != null and is_instance_valid(_controller_held_hand_card):
			var c_play := _controller_held_hand_card
			var did_re := _controller_hand_reordered
			_controller_held_hand_card = null
			_controller_hand_reordered = false
			if not did_re:
				_on_card_played(c_play)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventJoypadButton and event.pressed:
		var open_popup := _find_visible_popup_menu(get_tree().root)
		if open_popup != null:
			var vp := get_viewport()
			if event.button_index == JOY_BUTTON_A:
				var p_idx: int = open_popup.get_focused_item()
				if p_idx < 0 and open_popup.item_count > 0:
					var mp: Vector2 = open_popup.get_mouse_position()
					var row_h: float = maxf(1.0, float(open_popup.size.y) / float(open_popup.item_count))
					p_idx = clampi(int(mp.y / row_h), 0, open_popup.item_count - 1)
				if p_idx >= 0 and p_idx < open_popup.item_count:
					var ob := open_popup.get_parent() as OptionButton
					if ob:
						ob.select(p_idx)
						ob.item_selected.emit(p_idx)
					else:
						open_popup.index_pressed.emit(p_idx)
						open_popup.id_pressed.emit(open_popup.get_item_id(p_idx))
					open_popup.hide()
				vp.set_input_as_handled()
			elif event.button_index == JOY_BUTTON_B:
				open_popup.hide()
				vp.set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		_handle_joypad_button(event.button_index)
		return
	if not (event is InputEventKey and event.pressed): return
	var k: int = event.keycode

	match k:
		KEY_SPACE:
			if hud_manager.phase_ui_label:
				turn_manager.request_primary_action()
				get_viewport().set_input_as_handled()
			return
		KEY_TAB:
			if turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS and turn_manager.is_local_player_turn():
				combat_manager.cycle_next_attacker()
				get_viewport().set_input_as_handled()
			return
		KEY_P:
			turn_manager.pass_until_end_step = false
			turn_manager.advance_turn_phase(true)
			get_viewport().set_input_as_handled()
			return
		KEY_BACKSPACE:
			empty_mana_pool()
			get_viewport().set_input_as_handled()
			return
		KEY_F:
			hud_manager.open_zone_viewer("Library (Tutor)", library_stack)
			get_viewport().set_input_as_handled()
			return
		KEY_G:
			if hovered_card == null:
				hud_manager.open_zone_viewer("Graveyard", graveyard_stack)
				get_viewport().set_input_as_handled()
				return
		KEY_E:
			if hovered_card == null:
				hud_manager.open_zone_viewer("Exile", exile_stack)
				get_viewport().set_input_as_handled()
				return
		KEY_ENTER:
			resolve_top_stack_card()
			get_viewport().set_input_as_handled()
			return
		KEY_ESCAPE:
			close_top_modal_or_cancel()
			get_viewport().set_input_as_handled()
			return

	match k:
		KEY_Z:
			undo_last_action(); get_viewport().set_input_as_handled()
		KEY_D:
			if turn_manager.is_local_player_turn(): zone_manager.draw_card(); get_viewport().set_input_as_handled()
		KEY_U:
			if turn_manager.is_local_player_turn():
				if hovered_card and hovered_card.is_on_battlefield: zone_manager.untap_single_card(hovered_card)
				else: zone_manager.untap_all(local_player_id)
				get_viewport().set_input_as_handled()
		KEY_S:
			if turn_manager.is_local_player_turn(): zone_manager.shuffle_library(); get_viewport().set_input_as_handled()
		KEY_T:
			if not hovered_card and turn_manager.is_local_player_turn():
				hud_manager.open_token_spawner(); get_viewport().set_input_as_handled()
			elif hovered_card and hovered_card.is_on_battlefield:
				_on_card_clicked_on_battlefield(hovered_card, MOUSE_BUTTON_LEFT); get_viewport().set_input_as_handled()

	if hovered_card:
		match k:
			KEY_E: zone_manager.move_to_exile(hovered_card); get_viewport().set_input_as_handled()
			KEY_Y:
				if turn_manager.is_local_player_turn(): spawn_token_copy(hovered_card); get_viewport().set_input_as_handled()
			KEY_EQUAL:
				if hovered_card.has_method("modify_counters"):
					hovered_card.modify_counters(5 if event.shift_pressed else 1); run_state_based_actions(); get_viewport().set_input_as_handled()
			KEY_MINUS:
				if hovered_card.has_method("modify_counters"):
					hovered_card.modify_counters(-5 if event.shift_pressed else -1); run_state_based_actions(); get_viewport().set_input_as_handled()
			KEY_DELETE:
				if event.shift_pressed and hovered_card.has_method("clear_counters"):
					hovered_card.clear_counters(); run_state_based_actions(); get_viewport().set_input_as_handled()
			KEY_C:
				if hovered_card in command_zone_cards or hovered_card.is_on_battlefield or hovered_card in graveyard_stack or hovered_card in hand_cards:
					zone_manager.move_to_command_zone(hovered_card); get_viewport().set_input_as_handled()
			KEY_H:
				if hovered_card.is_on_battlefield or hovered_card in graveyard_stack:
					zone_manager.move_to_hand(hovered_card); get_viewport().set_input_as_handled()
			KEY_L:
				if hovered_card.is_on_battlefield: zone_manager.remove_from_battlefield(hovered_card)
				elif hovered_card in hand_cards: hand_cards.erase(hovered_card); zone_manager.update_hand_positions(true)
				elif hovered_card in graveyard_stack: graveyard_stack.erase(hovered_card)
				if event.shift_pressed: zone_manager.move_to_bottom_library(hovered_card)
				else: zone_manager.move_to_top_library(hovered_card)
				get_viewport().set_input_as_handled()
			KEY_G:
				if not hovered_card in graveyard_stack:
					if hovered_card in hand_cards: hand_cards.erase(hovered_card); zone_manager.update_hand_positions(true)
					zone_manager.move_to_graveyard(hovered_card); get_viewport().set_input_as_handled()
			KEY_A:
				if turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS and turn_manager.is_local_player_turn():
					combat_manager.handle_declare_attacker_key(hovered_card, event.shift_pressed)
				elif hud_manager.targeting_attachment != null:
					if hovered_card != hud_manager.targeting_attachment and hovered_card.is_on_battlefield:
						zone_manager.attach_card_to_creature(hud_manager.targeting_attachment, hovered_card)
					else: hud_manager.cancel_attachment_targeting()
				else:
					if event.shift_pressed and hovered_card.get("attached_to") != null: zone_manager.detach_card(hovered_card)
					else: hud_manager.start_attachment_targeting(hovered_card)
				get_viewport().set_input_as_handled()

var _mana_preview_cards: Array[Node3D] = []

func _clear_mana_preview() -> void:
	for c in _mana_preview_cards:
		if is_instance_valid(c) and c.has_method("set_highlight"):
			c.set_highlight(false)
	_mana_preview_cards.clear()

func _update_mana_preview_for_card(card: Node3D) -> void:
	_clear_mana_preview()
	if not is_instance_valid(card) or not turn_manager: return
	if turn_manager.priority_player_id != local_player_id: return
	var is_castable_zone: bool = (card in hand_cards) or (card in command_zone_cards) or (card in graveyard_stack) or (card in exile_stack)
	if not is_castable_zone: return
	if MagicRules.is_land(card.card_data): return
	var raw_cost: String = str(MagicRules.get_card_attribute(card.card_data, "mana_cost", ""))
	if raw_cost.is_empty(): return
	var is_cmd: bool = (card in command_zone_cards)
	var base_cost: String = get_taxed_mana_cost(card) if is_cmd else raw_cost
	var red := ContinuousEffectsEngine.get_cost_reduction(card.card_data, local_player_id, battlefield_lands, battlefield_non_lands)
	var final_cost: String = ContinuousEffectsEngine.apply_cost_reduction(base_cost, red)
	var s_ctx := {"type_line": MagicRules.get_card_type_line(card.card_data), "is_commander": is_cmd, "is_activated": false, "is_multicolored": card.card_data.get("colors", []).size() > 1}
	var to_tap := preview_auto_tap_sources(final_cost, local_player_id, s_ctx)
	for src_c in to_tap:
		if is_instance_valid(src_c) and src_c.has_method("set_highlight"):
			src_c.set_highlight(true)
			_mana_preview_cards.append(src_c)

func _on_card_hovered(card: Node3D) -> void:
	if is_modal_ui_open(): return
	hovered_card = card
	hud_manager.show_card_preview(card)
	_update_mana_preview_for_card(card)

func _on_card_unhovered(card: Node3D) -> void:
	if hovered_card == card:
		hovered_card = null
		hud_manager.hide_card_preview()
		_clear_mana_preview()

func put_library_card_onto_battlefield(card_node: Node3D, pid: int = local_player_id, enter_tapped: bool = false) -> void:
	if not card_node or not is_instance_valid(card_node): return
	if pid == local_player_id:
		library_stack.erase(card_node)
		for c in library_stack:
			if c.has_method("setup_library"): c.setup_library()
	else:
		var opp_lib: Array = player_libraries.get(pid, [])
		opp_lib.erase(card_node)
		opp_lib.shuffle()
		EventBus.play_sfx("shuffle")

	var is_land_card := MagicRules.is_land(card_node.card_data)
	var target_parent: Node3D = self
	if pid != local_player_id and player_stations.has(pid):
		target_parent = player_stations[pid]["lands_anchor"] if is_land_card else player_stations[pid]["non_lands_anchor"]

	var gt := card_node.global_transform
	card_node.reparent(target_parent, true)
	card_node.global_transform = gt
	card_node.rotation = Vector3.ZERO
	connect_card_signals(card_node)
	if card_node.has_method("make_active"): card_node.make_active(card_node.card_data)
	card_node.is_on_battlefield = true
	if card_node.collision_shape: card_node.collision_shape.disabled = false

	if enter_tapped:
		if not card_node.is_tapped: card_node.toggle_tap()
	else:
		_apply_etb_tapped_replacement(card_node, 0)
		if is_land_card: _apply_etb_choice_replacements(card_node, 0)

	if is_land_card: battlefield_lands.append(card_node)
	else: battlefield_non_lands.append(card_node)

	EventBus.notify_etb(card_node, "Library")
	check_and_queue_triggers("ETB", card_node)
	zone_manager.update_battlefield_positions(true)
	zone_manager.update_zone_counters()
	if pid == local_player_id:
		zone_manager.shuffle_library()
	run_state_based_actions()

func _on_tutor_card_selected(card_node: Node3D) -> void:
	if hud_manager.search_canvas and is_instance_valid(hud_manager.search_canvas):
		hud_manager.search_canvas.queue_free(); hud_manager.search_canvas = null
	library_stack.erase(card_node)
	for c in library_stack:
		if c.has_method("setup_library"): c.setup_library()
	var global_trans := card_node.global_transform
	card_node.reparent(hand_container, true)
	card_node.global_transform = global_trans
	if card_node.has_method("make_active"): card_node.make_active(card_node.card_data)
	connect_card_signals(card_node)
	hand_cards.append(card_node)
	zone_manager.update_hand_positions(true)
	zone_manager.update_zone_counters()
	zone_manager.shuffle_library()

func _on_card_clicked_on_battlefield(card_node: Node3D, button_index: int = MOUSE_BUTTON_LEFT) -> void:
	if is_modal_ui_open(): return
	if card_node and is_instance_valid(card_node) and card_node.has_meta("is_exiled_proxy") and bool(card_node.get_meta("is_exiled_proxy")):
		return
	if not is_network_multiplayer() and not hud_manager.active_target_callback.is_valid(): push_undo_snapshot()
	if hud_manager.active_target_callback.is_valid():
		hud_manager.select_target(card_node)
		return

	if not card_node.is_on_battlefield:
		if get_card_owner_id(card_node) == local_player_id:
			hud_manager.open_activated_abilities_menu(card_node)
		return

	if turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS and button_index == MOUSE_BUTTON_LEFT and turn_manager.is_local_player_turn():
		if combat_manager.pending_attacker != null and card_node != combat_manager.pending_attacker and get_card_controller_id(card_node) != local_player_id:
			var t_l := MagicRules.get_card_type_line(card_node.card_data).to_lower()
			if MagicRules.is_planeswalker(card_node.card_data) or "battle" in t_l:
				if combat_manager.assign_attacker_target(combat_manager.pending_attacker, card_node):
					if hud_manager: hud_manager.show_toast("Attacking %s" % str(card_node.card_data.get("name", "Target")), Color(0.95, 0.78, 0.35, 1.0))
					sync_network_state()
				return
		if get_card_owner_id(card_node) == local_player_id and MagicRules.is_creature(card_node.card_data, 0, card_node):
			if combat_manager.handle_declare_attacker_key(card_node, false):
				if bool(card_node.get("is_attacking")):
					var living_opps := 0
					for op in [1, 2, 3, 4]:
						if op != local_player_id and not is_player_eliminated(op): living_opps += 1
					if living_opps >= 2:
						combat_manager.pending_attacker = card_node
						if hud_manager: hud_manager.show_toast("Tap an opponent's Placard, Planeswalker, or Battle to aim attack", Color(1.0, 0.85, 0.4, 1.0))
				sync_network_state()
				return

	if turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_BLOCKERS and button_index == MOUSE_BUTTON_LEFT:
		if combat_manager.handle_declare_blocker_click(card_node):
			return

	if button_index == MOUSE_BUTTON_RIGHT or (Input.is_key_pressed(KEY_SHIFT) and button_index == MOUSE_BUTTON_LEFT):
		if get_card_owner_id(card_node) != local_player_id:
			return
		hud_manager.open_activated_abilities_menu(card_node)
		return

	if not turn_manager.holds_priority() and hud_manager.targeting_attachment == null:
		return

	if hud_manager.targeting_attachment != null:
		zone_manager.attach_card_to_creature(hud_manager.targeting_attachment, card_node)
		return

	if get_card_owner_id(card_node) != local_player_id:
		return

	var mana_abilities := OracleParser.parse_mana_abilities(card_node.card_data, card_node)
	var has_extra_act := false
	if card_node.has_method("get_activated_abilities"):
		for act_ab in card_node.get_activated_abilities():
			var act_eff := str(act_ab.get("effect_raw", "")).to_lower()
			if not ("add " in act_eff and ("mana" in act_eff or "{" in act_eff)):
				has_extra_act = true
				break
	if not has_extra_act and "parsed_abilities" in card_node and int(card_node.parsed_abilities.get("crew_cost", 0)) > 0:
		has_extra_act = true
	if not has_extra_act and MagicRules.is_planeswalker(card_node.card_data):
		has_extra_act = true
	if not mana_abilities.is_empty() and not card_node.is_tapped and not has_extra_act:
		if mana_abilities.size() == 1:
			var ab: Dictionary = mana_abilities[0]
			var cols: Array = ab.get("colors", [])
			var combo: Array = ab.get("fixed_combo", [])
			var is_simple: bool = (cols.size() == 1 or not combo.is_empty()) and int(ab.get("life_cost", 0)) == 0 and str(ab.get("mana_cost", "")).is_empty() and not bool(ab.get("sac_cost", false)) and str(ab.get("restriction", "")).is_empty()
			if is_simple:
				add_mana_from_ability(card_node, ab, str(cols[0]) if not cols.is_empty() else "")
				return
		hud_manager.show_mana_ability_popup(card_node, mana_abilities)
	else:
		hud_manager.open_activated_abilities_menu(card_node)


func start_mulligan_phase() -> void:
	mulligan_phase_active = true
	mulligan_count = 0
	mulligan_bottom_remaining = 0
	hud_manager.show_mulligan_ui()

func perform_mulligan() -> void:
	if not mulligan_phase_active: return
	mulligan_count += 1
	for c in hand_cards.duplicate():
		if is_instance_valid(c):
			hand_cards.erase(c)
			zone_manager.move_to_top_library(c)
	zone_manager.shuffle_library()
	for i in range(min(7, library_stack.size())):
		zone_manager.draw_card()
	hud_manager.update_mulligan_ui()

func confirm_keep_hand() -> void:
	if not mulligan_phase_active: return
	# Commander rules: first mulligan is free; subsequent mulligans bottom (mulligan_count - 1) cards
	var to_bottom: int = max(0, mulligan_count - 1)
	if to_bottom == 0:
		finish_mulligan_phase()
	else:
		mulligan_bottom_remaining = to_bottom
		hud_manager.update_mulligan_ui()

var _net_mulligan_ready: Dictionary = {}

func _check_all_mulligans_ready() -> void:
	if not is_network_multiplayer() or not (network_manager != null and network_manager.is_hosting): return
	var ready_cnt := 0
	var total_h := network_manager.seat_to_peer.size()
	for s_id in network_manager.seat_to_peer.keys():
		if bool(_net_mulligan_ready.get(int(s_id), false)):
			ready_cnt += 1
	if ready_cnt < total_h:
		if not mulligan_phase_active and hud_manager and hud_manager.has_method("show_dice_roll_banner"):
			hud_manager.show_dice_roll_banner("Waiting for players (%d/%d ready)..." % [ready_cnt, total_h])
		return
	network_manager.dispatch_game_action("ALL_MULLIGANS_DONE", {"starting_pid": starting_player_id})
	_begin_turn_one_after_mulligans()

func _begin_turn_one_after_mulligans() -> void:
	game_started = true
	mulligan_phase_active = false
	mulligan_bottom_remaining = 0
	_net_mulligan_ready.clear()
	if hud_manager:
		hud_manager.hide_mulligan_ui()
		if hud_manager.has_method("hide_dice_roll_banner"):
			hud_manager.hide_dice_roll_banner()
		if hud_manager.has_method("set_game_setup_complete"):
			hud_manager.set_game_setup_complete(true)
	turn_manager.set_starting_player(starting_player_id)
	turn_manager.advance_turn_phase(false)
	if not is_network_multiplayer() or (network_manager != null and network_manager.is_hosting):
		sync_network_state()

func finish_mulligan_phase() -> void:
	mulligan_phase_active = false
	mulligan_bottom_remaining = 0
	hud_manager.hide_mulligan_ui()
	if is_network_multiplayer():
		_net_mulligan_ready[local_player_id] = true
		var h_names: Array[String] = []
		for hc in hand_cards:
			if is_instance_valid(hc): h_names.append(str(hc.card_data.get("name", "")))
		network_manager.dispatch_game_action("MULLIGAN_READY", {"pid": local_player_id, "hand_names": h_names})
		if (network_manager != null and network_manager.is_hosting):
			var waiting_others := false
			for s_id in network_manager.seat_to_peer.keys():
				if not bool(_net_mulligan_ready.get(int(s_id), false)):
					waiting_others = true; break
			if waiting_others and hud_manager and hud_manager.has_method("show_dice_roll_banner"):
				hud_manager.show_dice_roll_banner("Waiting for other players to finish mulligans...")
			_check_all_mulligans_ready()
		else:
			if hud_manager and hud_manager.has_method("show_dice_roll_banner"):
				hud_manager.show_dice_roll_banner("Waiting for host/players to finish mulligans...")
		return
	_begin_turn_one_after_mulligans()

func _on_card_played(card_node: Node3D) -> void:
	if not is_network_multiplayer() and not (card_node in active_stack): push_undo_snapshot()
	if card_node in active_stack:
		if hud_manager.active_target_callback.is_valid():
			hud_manager.select_target(card_node)
		elif hud_manager.has_method("open_stack_inspector_popup"):
			hud_manager.open_stack_inspector_popup(card_node)
		return
	if mulligan_phase_active:
		if mulligan_bottom_remaining > 0 and card_node in hand_cards:
			hand_cards.erase(card_node)
			zone_manager.move_to_bottom_library(card_node)
			zone_manager.update_hand_positions(true)
			mulligan_bottom_remaining -= 1
			if mulligan_bottom_remaining <= 0:
				finish_mulligan_phase()
			else:
				hud_manager.update_mulligan_ui()
		return
	if card_node in graveyard_stack:
		hud_manager.open_zone_viewer("%s's Graveyard" % get_player_display_name(local_player_id), graveyard_stack, local_player_id)
		return
	if card_node in exile_stack:
		hud_manager.open_zone_viewer("%s's Exile" % get_player_display_name(local_player_id), exile_stack, local_player_id)
		return
	for pid in player_graveyards.keys():
		var gy_arr: Array = player_graveyards[pid]
		if card_node in gy_arr:
			hud_manager.open_zone_viewer("%s's Graveyard" % get_player_display_name(int(pid)), gy_arr, int(pid))
			return
	for pid in player_exile.keys():
		var ex_arr: Array = player_exile[pid]
		if card_node in ex_arr:
			hud_manager.open_zone_viewer("%s's Exile" % get_player_display_name(int(pid)), ex_arr, int(pid))
			return

	if not turn_manager.holds_priority(local_player_id): return

	# Multi-face chooser for MDFCs, Split cards (incl. Fuse), Rooms, and Adventures
	if MagicRules.has_multiple_faces(card_node.card_data) and (MagicRules.is_modal_dfc(card_node.card_data) or MagicRules.is_split(card_node.card_data) or MagicRules.is_room(card_node.card_data) or MagicRules.is_adventure(card_node.card_data)):
		var f0 := MagicRules.get_face_data(card_node.card_data, 0)
		var f1 := MagicRules.get_face_data(card_node.card_data, 1)
		var options: Array = [
			{"label": "%s (%s)" % [f0.get("name", "Front"), f0.get("mana_cost", "Land" if MagicRules.is_land(card_node.card_data, 0) else "")], "face_index": 0, "fuse": false},
			{"label": "%s (%s)" % [f1.get("name", "Back"), f1.get("mana_cost", "Land" if MagicRules.is_land(card_node.card_data, 1) else "")], "face_index": 1, "fuse": false}
		]
		if MagicRules.is_split(card_node.card_data) and "fuse" in MagicRules.get_card_combined_text(card_node.card_data):
			options.append({"label": "FUSE: %s + %s (%s%s)" % [f0.get("name", ""), f1.get("name", ""), f0.get("mana_cost", ""), f1.get("mana_cost", "")], "face_index": 0, "fuse": true})
		hud_manager.open_face_choice_popup(card_node, "CHOOSE SIDE TO PLAY", options, func(chosen):
			_cast_card_face(card_node, int(chosen["face_index"]), bool(chosen["fuse"]))
		)
		return

	if card_node in hand_cards and turn_manager.is_local_player_turn() and "parsed_abilities" in card_node:
		var pa_h: Dictionary = card_node.parsed_abilities
		var ft_c: String = str(pa_h.get("foretell_cost", ""))
		var pl_c: String = str(pa_h.get("plot_cost", ""))
		var sp_n: int = int(pa_h.get("suspend_count", 0))
		var sp_c: String = str(pa_h.get("suspend_cost", ""))
		var kw_c_h: Dictionary = pa_h.get("kw_costs", {})
		var cyc_c: String = str(kw_c_h.get("cycling", ""))
		var cyc_t: String = str(pa_h.get("cycling_type", ""))
		var trm_c: String = str(kw_c_h.get("transmute", ""))
		var rnf_c: String = str(kw_c_h.get("reinforce", ""))
		var rnf_n: int = int(pa_h.get("kw_numbers", {}).get("reinforce", 0))
		if not ft_c.is_empty() or not pl_c.is_empty() or (sp_n > 0 and not sp_c.is_empty()) or not cyc_c.is_empty() or not trm_c.is_empty() or not rnf_c.is_empty():
			var alt_opts: Array[String] = []
			var normal_mc := str(MagicRules.get_card_attribute(card_node.card_data, "mana_cost", "", 0)).strip_edges()
			if not normal_mc.is_empty() or MagicRules.is_land(card_node.card_data, 0):
				alt_opts.append("Cast Normally")
			if not ft_c.is_empty(): alt_opts.append("Foretell ({2})")
			if not pl_c.is_empty(): alt_opts.append("Plot (%s)" % pl_c)
			if sp_n > 0 and not sp_c.is_empty(): alt_opts.append("Suspend %d (%s)" % [sp_n, sp_c])
			if not cyc_c.is_empty(): alt_opts.append("%s (%s)" % [((cyc_t.capitalize() + "cycling") if not cyc_t.is_empty() else "Cycling"), cyc_c])
			if not trm_c.is_empty(): alt_opts.append("Transmute (%s)" % trm_c)
			if not rnf_c.is_empty(): alt_opts.append("Reinforce %d (%s)" % [rnf_n, rnf_c])
			hud_manager.open_choice_popup(str(card_node.card_data.get("name", "Card")).to_upper(), alt_opts, func(idx: int):
				var chosen_lbl := alt_opts[idx]
				if chosen_lbl == "Cast Normally":
					_cast_card_face(card_node, 0, false)
				elif chosen_lbl.begins_with("Foretell"):
					exile_with_alt_mechanic(card_node, "foretell", "{2}")
				elif chosen_lbl.begins_with("Plot"):
					exile_with_alt_mechanic(card_node, "plot", pl_c)
				elif chosen_lbl.begins_with("Suspend"):
					exile_with_alt_mechanic(card_node, "suspend", sp_c, sp_n)
				elif "cycling" in chosen_lbl.to_lower():
					if can_pay_and_drain_cost(cyc_c, local_player_id, {"is_activated": true}):
						hand_cards.erase(card_node); zone_manager.move_to_graveyard(card_node); zone_manager.update_hand_positions(true)
						if cyc_t.is_empty(): draw_card()
						else: AbilityResolver._handle_library_search("search your library for a " + cyc_t + " card, reveal it, put it into your hand, then shuffle", self, local_player_id, null)
				elif chosen_lbl.begins_with("Transmute"):
					if turn_manager.can_act_sorcery_speed(local_player_id) and can_pay_and_drain_cost(trm_c, local_player_id, {"is_activated": true}):
						hand_cards.erase(card_node); zone_manager.move_to_graveyard(card_node); zone_manager.update_hand_positions(true)
						var mv := int(float(card_node.card_data.get("cmc", 0.0)))
						AbilityResolver._handle_library_search("search your library for a card with mana value %d, reveal it, put it into your hand, then shuffle" % mv, self, local_player_id, null)
				elif chosen_lbl.begins_with("Reinforce"):
					hud_manager.start_generic_targeting("REINFORCE %d — TARGET CREATURE" % rnf_n, func(tgt):
						if tgt is Node3D and is_instance_valid(tgt) and can_pay_and_drain_cost(rnf_c, local_player_id, {"is_activated": true}):
							hand_cards.erase(card_node); zone_manager.move_to_graveyard(card_node); zone_manager.update_hand_positions(true)
							if tgt.has_method("modify_counters"): tgt.modify_counters(rnf_n)
					, "creature", card_node)
			)
			return
	_cast_card_face(card_node, 0, false)


func _does_mana_match_context(restriction: String, chosen_type: String, spell_context: Dictionary) -> bool:
	if restriction.is_empty(): return true
	var tl := str(spell_context.get("type_line", "")).to_lower()
	var is_act := bool(spell_context.get("is_activated", false))
	match restriction:
		"activated": return is_act
		"creature": return (not is_act) and ("creature" in tl)
		"artifact": return (not is_act) and ("artifact" in tl)
		"enchantment": return (not is_act) and ("enchantment" in tl)
		"planeswalker": return (not is_act) and ("planeswalker" in tl)
		"instant_or_sorcery": return (not is_act) and ("instant" in tl or "sorcery" in tl)
		"commander": return (not is_act) and bool(spell_context.get("is_commander", false))
		"legendary": return (not is_act) and ("legendary" in tl)
		"multicolored": return (not is_act) and bool(spell_context.get("is_multicolored", false))
		"non_nonartifact": return is_act or ("artifact" in tl)
		"non_creature": return is_act or not ("creature" in tl)
		"chosen_type":
			if is_act or not ("creature" in tl): return false
			if chosen_type.is_empty(): return true
			return chosen_type.to_lower() in tl
	return true

func get_bonus_mana_for_tap(card_node: Node3D, base_cols: Array, tapper_id: int) -> Array[String]:
	var extra: Array[String] = []
	if not is_instance_valid(card_node) or base_cols.is_empty():
		return extra
	var tl := MagicRules.get_card_type_line(card_node.card_data).to_lower()
	var is_land_card := MagicRules.is_land(card_node.card_data)
	var base_c := str(base_cols[0])

	for b in eot_mana_bonuses:
		if not bool(b.get("all_players", true)) and int(b.get("owner_id", 0)) != tapper_id:
			continue
		var flt := str(b.get("filter", "land")).to_lower()
		var flt_ok := (flt == "land" and is_land_card) or (flt in tl)
		if flt_ok:
			var ac := str(b.get("add_color", ""))
			extra.append(base_c if ac.is_empty() else ac)

	var mult := 1
	var sym_rx := MagicRules.rx("adds?(?:\\s+an\\s+additional)?\\s+\\{([WUBRGC])\\}")
	for perm in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(perm) or not perm.is_on_battlefield: continue
		var p_ctrl := get_card_controller_id(perm)
		var ol := str(MagicRules.get_card_attribute(perm.card_data, "oracle_text", "")).to_lower()
		if "tap a permanent for mana" in ol or "tap a land for mana" in ol:
			if p_ctrl == tapper_id and ("permanent" in ol or is_land_card):
				if "three times" in ol: mult *= 3
				elif "twice as much" in ol: mult *= 2
		for line in ol.split("\n"):
			if not ("for mana" in line): continue
			var is_all_p := ("whenever a player taps" in line) or ("whenever any player taps" in line)
			var is_you := ("whenever you tap" in line) and (p_ctrl == tapper_id)
			if not is_all_p and not is_you: continue
			var type_ok := false
			if "basic land" in line: type_ok = is_land_card and ("basic" in tl)
			elif "nonbasic land" in line: type_ok = is_land_card and not ("basic" in tl)
			elif "an island" in line or "a island" in line: type_ok = "island" in tl
			elif "a swamp" in line: type_ok = "swamp" in tl
			elif "a mountain" in line: type_ok = "mountain" in tl
			elif "a forest" in line: type_ok = "forest" in tl
			elif "a plains" in line: type_ok = "plains" in tl
			elif "a land" in line: type_ok = is_land_card
			elif "a creature" in line: type_ok = MagicRules.is_creature(card_node.card_data, 0, card_node)
			if not type_ok: continue
			var sm := sym_rx.search(line.to_upper())
			if sm:
				extra.append(sm.get_string(1).to_upper())
			elif "any type" in line or "that much mana" in line or "chosen color" in line or "additional mana" in line:
				extra.append(base_c)
	if mult > 1:
		for _mi in range(mult - 1):
			for bc in base_cols:
				extra.append(str(bc))
	return extra

func add_mana_from_ability(card_node: Node3D, ab: Dictionary, chosen_color: String = "") -> void:
	if not is_instance_valid(card_node): return
	var tap_cost: bool = bool(ab.get("tap_cost", true))
	if tap_cost and card_node.is_tapped: return
	var mana_cost: String = str(ab.get("mana_cost", ""))
	var life_cost: int = int(ab.get("life_cost", 0))
	var sac_cost: bool = bool(ab.get("sac_cost", false))
	var owner_id: int = get_card_owner_id(card_node)
	if life_cost > 0 and int(player_life.get(owner_id, 0)) <= life_cost:
		return
	if not mana_cost.is_empty():
		var pay_ctx_m: Dictionary = {"is_activated": true}
		if tap_cost: pay_ctx_m["exclude_source"] = card_node
		if not can_pay_and_drain_cost(mana_cost, owner_id, pay_ctx_m):
			if owner_id == local_player_id and hud_manager and hud_manager.has_method("show_toast"):
				hud_manager.show_toast("Not enough mana to pay %s!" % mana_cost, Color(1.0, 0.45, 0.30, 1.0))
			return
	if tap_cost and not card_node.is_tapped:
		card_node.toggle_tap()
		event_ledger.log_event(GameEventLedger.EventType.CARD_TAPPED, {"card_name": card_node.card_data.get("name", "")})
	if life_cost > 0:
		modify_life(owner_id, -life_cost)

	var fixed_combo: Array = ab.get("fixed_combo", [])
	var cols: Array = ab.get("colors", [])
	var amt: int = int(ab.get("amount", 1))
	var restriction: String = str(ab.get("restriction", ""))
	var chosen_type: String = str(ab.get("chosen_type", ""))
	var spawned_cols: Array = []

	if not fixed_combo.is_empty():
		for fc in fixed_combo:
			var c_s := str(fc)
			if restriction.is_empty():
				mana_pool[c_s] += 1
			else:
				restricted_mana.append({"color": c_s, "restriction": restriction, "chosen_type": chosen_type})
			spawned_cols.append(c_s)
	else:
		var c_pick := chosen_color if not chosen_color.is_empty() else (str(cols[0]) if not cols.is_empty() else "C")
		var track_cmd_bonus: bool = bool(ab.get("commander_etb_counters", false)) and owner_id == local_player_id
		for _i in range(amt):
			if restriction.is_empty():
				mana_pool[c_pick] += 1
				if track_cmd_bonus:
					commander_mana_bonus_pool[c_pick] = int(commander_mana_bonus_pool.get(c_pick, 0)) + 1
			else:
				restricted_mana.append({"color": c_pick, "restriction": restriction, "chosen_type": chosen_type})
			spawned_cols.append(c_pick)

	if not spawned_cols.is_empty():
		var bonus_cols := get_bonus_mana_for_tap(card_node, spawned_cols, owner_id)
		for bc in bonus_cols:
			if restriction.is_empty():
				mana_pool[bc] = int(mana_pool.get(bc, 0)) + 1
			else:
				restricted_mana.append({"color": bc, "restriction": restriction, "chosen_type": chosen_type})
			spawned_cols.append(bc)
		spawn_mana_produced_animation(card_node, spawned_cols)
	if is_instance_valid(card_node):
		var m_ol := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "")).to_lower()
		for m_line in m_ol.split("\n"):
			if "when you next cast" in m_line and "copy that spell" in m_line:
				if not delayed_spell_copy_triggers.has(owner_id):
					delayed_spell_copy_triggers[owner_id] = []
				delayed_spell_copy_triggers[owner_id].append({
					"require_x": "{x}" in m_line,
					"require_instant_sorcery": ("instant or sorcery" in m_line),
					"source": str(card_node.card_data.get("name", "Mana Ability"))
				})
	if sac_cost and is_instance_valid(card_node):
		var sac_cr := str(ab.get("cost_raw", "")).to_lower()
		var self_fn := str(card_node.card_data.get("name", "")).to_lower().split(" // ")[0].strip_edges()
		var self_sn := self_fn.split(",")[0].strip_edges() if "," in self_fn else self_fn
		var is_self_sac_m := sac_cr.is_empty() or ("sacrifice ~" in sac_cr) or ("sacrifice this" in sac_cr) or (not self_fn.is_empty() and ("sacrifice " + self_fn) in sac_cr) or (self_sn.length() >= 3 and ("sacrifice " + self_sn) in sac_cr)
		if is_self_sac_m:
			zone_manager.move_to_graveyard(card_node)
	EventBus.notify_mana(mana_pool)

func _collect_deck_creature_types(pid: int) -> Array[String]:
	var counts := {}
	var pools: Array = []
	if pid == local_player_id:
		pools.append_array(command_zone_cards)
		pools.append_array(hand_cards)
		pools.append_array(library_stack)
		pools.append_array(graveyard_stack)
	else:
		pools.append_array(player_command_zones.get(pid, []))
		pools.append_array(player_hands.get(pid, []))
		pools.append_array(player_libraries.get(pid, []))
		pools.append_array(player_graveyards.get(pid, []))
	for c in battlefield_non_lands:
		if is_instance_valid(c) and get_card_owner_id(c) == pid: pools.append(c)
	for c in pools:
		if not is_instance_valid(c): continue
		var tl := MagicRules.get_card_type_line(c.card_data)
		if "—" in tl and "creature" in tl.to_lower():
			var sub_part := tl.split("—")[1].strip_edges()
			for t in sub_part.split(" "):
				var clean_t := t.strip_edges()
				if not clean_t.is_empty():
					counts[clean_t] = int(counts.get(clean_t, 0)) + 1
	var sorted_types: Array[String] = []
	for k in counts.keys(): sorted_types.append(str(k))
	sorted_types.sort_custom(func(a, b): return int(counts[a]) > int(counts[b]))
	for common in ["Human", "Elf", "Goblin", "Zombie", "Wizard", "Dragon", "Soldier", "Spirit", "Vampire", "Angel", "Warrior", "Beast"]:
		if not (common in sorted_types): sorted_types.append(common)
	return sorted_types

func _apply_etb_choice_replacements(card_node: Node3D, face_index: int = 0) -> void:
	if not is_instance_valid(card_node): return
	var oracle_lower := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_index)).to_lower()
	var owner_id: int = get_card_owner_id(card_node)
	if "enters" in oracle_lower and "choose a creature type" in oracle_lower:
		var types := _collect_deck_creature_types(owner_id)
		if owner_id == local_player_id and hud_manager and hud_manager.has_method("open_etb_creature_type_popup"):
			hud_manager.open_etb_creature_type_popup(card_node, types, func(chosen_t: String):
				if is_instance_valid(card_node):
					card_node.set_meta("chosen_creature_type", chosen_t)
					refresh_playable_card_glows()
			)
		elif not types.is_empty():
			card_node.set_meta("chosen_creature_type", types[0])
	if "enters" in oracle_lower and "choose a color" in oracle_lower:
		if owner_id == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
			hud_manager.open_choice_popup("CHOOSE A COLOR (%s)" % str(card_node.card_data.get("name", "Card")).to_upper(), ["White (W)", "Blue (U)", "Black (B)", "Red (R)", "Green (G)"], func(idx: int):
				var cols := ["W", "U", "B", "R", "G"]
				if is_instance_valid(card_node) and idx >= 0 and idx < cols.size():
					card_node.set_meta("chosen_color", cols[idx])
			)
		else:
			card_node.set_meta("chosen_color", "W")

func _should_enter_tapped_from_statics(card_node: Node3D, face_index: int = 0) -> bool:
	if not is_instance_valid(card_node): return false
	var card_ctrl := get_card_controller_id(card_node)
	var tl := MagicRules.get_card_type_line(card_node.card_data, face_index).to_lower()
	var is_creat := MagicRules.is_creature(card_node.card_data, face_index, card_node)
	var is_art := "artifact" in tl
	var is_ench := "enchantment" in tl
	var is_pw := MagicRules.is_planeswalker(card_node.card_data, face_index)
	var is_lnd := MagicRules.is_land(card_node.card_data, face_index)
	var is_nonbasic_lnd := is_lnd and not ("basic" in tl)
	for perm in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(perm) or not perm.is_on_battlefield or perm == card_node: continue
		if "abilities_removed" in perm and bool(perm.abilities_removed): continue
		var perm_ctrl := get_card_controller_id(perm)
		var ol := str(MagicRules.get_card_attribute(perm.card_data, "oracle_text", "")).to_lower()
		for raw_line in ol.split("\n"):
			var line := OracleParser.REMINDER_REGEX.sub(raw_line, "", true).strip_edges() if OracleParser.REMINDER_REGEX else raw_line.strip_edges()
			if not ("enter tapped" in line or "enter the battlefield tapped" in line): continue
			if "enter untapped" in line or "enter the battlefield untapped" in line: continue
			if "your opponents control" in line or "an opponent controls" in line or "opponents control" in line:
				if card_ctrl == perm_ctrl: continue
			elif "you control" in line:
				if card_ctrl != perm_ctrl: continue
			var subj := line.split("enter")[0]
			var type_hit := false
			if "permanent" in subj: type_hit = true
			if "creature" in subj and is_creat: type_hit = true
			if "artifact" in subj and is_art: type_hit = true
			if "enchantment" in subj and is_ench: type_hit = true
			if "planeswalker" in subj and is_pw: type_hit = true
			if "nonbasic land" in subj and is_nonbasic_lnd: type_hit = true
			if "land" in subj and not ("nonbasic land" in subj) and not ("nonland" in subj) and is_lnd: type_hit = true
			if "gate" in subj and ("gate" in tl): type_hit = true
			if type_hit:
				return true
	return false

func _apply_etb_tapped_replacement(card_node: Node3D, face_index: int = 0) -> void:
	if _should_enter_tapped_from_statics(card_node, face_index):
		card_node.is_tapped = true
		return
	var oracle_text := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_index))
	var parsed := OracleParser.parse_oracle_text(oracle_text)
	var etb_info: Dictionary = parsed.get("etb_tapped", {})
	var mode: String = str(etb_info.get("mode", "none"))
	var owner_id: int = get_card_owner_id(card_node)

	match mode:
		"always":
			card_node.is_tapped = true
		"unless":
			var cond: String = str(etb_info.get("condition", ""))
			card_node.is_tapped = not AbilityResolver.evaluate_condition(cond, card_node, self, owner_id)
		"shock_pay_life":
			var life_cost: int = int(etb_info.get("pay_life", 2))
			card_node.is_tapped = true
			if owner_id == local_player_id and int(player_life.get(owner_id, 0)) > life_cost:
				var c_id := card_node.get_instance_id()
				hud_manager.open_choice_popup(
					"%s — ENTER UNTAPPED?" % str(card_node.card_data.get("name", "Land")).to_upper(),
					["Pay %d Life (Enter Untapped)" % life_cost, "Enter Tapped"],
					func(choice_idx: int):
						var c_ref := instance_from_id(c_id) as Node3D
						if choice_idx == 0 and c_ref and is_instance_valid(c_ref):
							c_ref.is_tapped = false
							modify_life(owner_id, -life_cost)
							zone_manager.update_battlefield_positions(true)
				)
		_:
			card_node.is_tapped = false

func cast_revealed_spell_immediately(card_node: Node3D, caster_id: int, without_paying_mana: bool = true) -> void:
	if not card_node or not is_instance_valid(card_node): return
	# Resolution-time casts (Cascade, Discover, impulse-cast) bypass sorcery-speed timing (CR 608.2g)
	if card_node.has_method("make_active"): card_node.make_active(card_node.card_data)
	connect_card_signals(card_node)
	card_node.set_meta("owner_id", caster_id)
	if without_paying_mana:
		var ol := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "")).to_lower()
		if "target" in ol:
			var req := OracleParser.extract_target_requirement(ol)
			if caster_id != local_player_id:
				var tgt = ai_controller.pick_ai_target(caster_id, ol)
				if tgt == null: return
				card_node.set_meta("chosen_target", tgt)
				card_node.set_meta("target_requirement", req)
				zone_manager.move_to_stack(card_node)
			else:
				hud_manager.start_generic_targeting("SELECT TARGET FOR %s" % str(card_node.card_data.get("name", "SPELL")), func(chosen_tgt):
					card_node.set_meta("chosen_target", chosen_tgt)
					card_node.set_meta("target_requirement", req)
					zone_manager.move_to_stack(card_node)
				, req, card_node)
		else:
			zone_manager.move_to_stack(card_node)
	else:
		_cast_card_face(card_node, 0, false)

func _encode_cipher_spell(cipher_card: Node3D) -> void:
	if not is_instance_valid(cipher_card): return
	var c_owner: int = get_card_owner_id(cipher_card)
	var c_cands: Array[Node3D] = []
	for cr in battlefield_non_lands:
		if is_instance_valid(cr) and cr.is_on_battlefield and get_card_controller_id(cr) == c_owner and MagicRules.is_creature(cr.card_data, 0, cr):
			c_cands.append(cr)
	if c_cands.is_empty():
		zone_manager.move_to_graveyard(cipher_card)
		return
	var do_encode := func(host_c: Node3D):
		if not is_instance_valid(cipher_card) or not is_instance_valid(host_c): return
		var enc_arr: Array = host_c.get_meta("cipher_encoded_cards") if host_c.has_meta("cipher_encoded_cards") else []
		enc_arr.append(cipher_card)
		host_c.set_meta("cipher_encoded_cards", enc_arr)
		var lk_ci: Array = host_c.get_meta("linked_exiled_cards") if host_c.has_meta("linked_exiled_cards") else []
		lk_ci.append(cipher_card)
		host_c.set_meta("linked_exiled_cards", lk_ci)
		cipher_card.set_meta("exiled_under_card", host_c)
		zone_manager.move_to_exile(cipher_card)
		zone_manager.update_battlefield_positions(true)
	if c_owner == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
		var cio: Array[String] = []
		for cc in c_cands: cio.append("Encode on %s" % str(cc.card_data.get("name", "Creature")))
		cio.append("Decline (Graveyard)")
		hud_manager.open_choice_popup("CIPHER — ENCODE ON CREATURE", cio, func(cii: int):
			if cii >= 0 and cii < c_cands.size(): do_encode.call(c_cands[cii])
			elif is_instance_valid(cipher_card): zone_manager.move_to_graveyard(cipher_card)
		)
	else:
		do_encode.call(c_cands[0])

func _trigger_cipher_encoded(cipher_card: Node3D, ctrl_id: int) -> void:
	if not is_instance_valid(cipher_card): return
	var eff_ci := str(MagicRules.get_card_attribute(cipher_card.card_data, "oracle_text", ""))
	var req_ci := OracleParser.extract_target_requirement(eff_ci)
	if ctrl_id == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
		hud_manager.open_choice_popup("CIPHER — CAST COPY OF %s?" % str(cipher_card.card_data.get("name", "Spell")).to_upper(), ["Cast Free Copy", "Decline"], func(ci: int):
			if ci == 0 and is_instance_valid(cipher_card):
				_push_ability_to_stack(cipher_card, {"effect_raw": eff_ci, "target_requirement": req_ci}, "Cipher Copy")
		)
	else:
		_push_ability_to_stack(cipher_card, {"effect_raw": eff_ci, "target_requirement": req_ci}, "Cipher Copy")

func _begin_haunt_exile(haunt_card: Node3D) -> void:
	if not is_instance_valid(haunt_card): return
	var h_owner: int = get_card_owner_id(haunt_card)
	var creats: Array[Node3D] = []
	for c in battlefield_non_lands:
		if is_instance_valid(c) and c.is_on_battlefield and MagicRules.is_creature(c.card_data, 0, c):
			creats.append(c)
	zone_manager.move_to_exile(haunt_card)
	if creats.is_empty(): return
	var attach_haunt := func(tgt_v: Variant):
		if tgt_v is Node3D and is_instance_valid(tgt_v) and is_instance_valid(haunt_card):
			var tgt_c := tgt_v as Node3D
			var hb: Array = tgt_c.get_meta("haunted_by_cards") if tgt_c.has_meta("haunted_by_cards") else []
			if not (haunt_card in hb): hb.append(haunt_card)
			tgt_c.set_meta("haunted_by_cards", hb)
			haunt_card.set_meta("haunting_target", tgt_c)
			var lk_h: Array = tgt_c.get_meta("linked_exiled_cards") if tgt_c.has_meta("linked_exiled_cards") else []
			if not (haunt_card in lk_h): lk_h.append(haunt_card)
			tgt_c.set_meta("linked_exiled_cards", lk_h)
			haunt_card.set_meta("exiled_under_card", tgt_c)
			zone_manager.update_battlefield_positions(true)
	if h_owner == local_player_id and hud_manager and hud_manager.has_method("start_generic_targeting"):
		hud_manager.start_generic_targeting("HAUNT — TARGET CREATURE", attach_haunt, "creature", haunt_card, "haunt target creature")
	else:
		attach_haunt.call(creats[0])

func _trigger_haunt_effect(haunt_card: Node3D) -> void:
	if not is_instance_valid(haunt_card): return
	var h_owner: int = get_card_owner_id(haunt_card)
	var h_ol: String = str(MagicRules.get_card_attribute(haunt_card.card_data, "oracle_text", ""))
	for line in h_ol.split("\n"):
		var ll := line.to_lower()
		if "when " in ll and "creature it haunts dies" in ll and "," in line:
			var eff_h := line.substr(line.find(",") + 1).strip_edges()
			_push_ability_to_stack(haunt_card, {"effect_raw": eff_h, "target_requirement": OracleParser.extract_target_requirement(eff_h)}, "Haunt")

func _check_recover_triggers(gy_owner: int, died_card: Node3D) -> void:
	var gy_pool: Array = graveyard_stack if gy_owner == local_player_id else player_graveyards.get(gy_owner, [])
	for rc in gy_pool.duplicate():
		if not is_instance_valid(rc) or rc == died_card or not ("parsed_abilities" in rc): continue
		var rec_cost: String = str(rc.parsed_abilities.get("kw_costs", {}).get("recover", ""))
		if rec_cost.is_empty(): continue
		var rc_ref: Node3D = rc as Node3D
		if gy_owner == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup") and can_player_potentially_afford(rec_cost, gy_owner):
			hud_manager.open_choice_popup("RECOVER — %s (%s)?" % [str(rc.card_data.get("name", "Card")).to_upper(), rec_cost], ["Pay %s (Return to Hand)" % rec_cost, "Decline (Exile)"], func(ri: int):
				if not is_instance_valid(rc_ref): return
				if ri == 0 and can_pay_and_drain_cost(rec_cost, gy_owner):
					zone_manager.move_to_hand(rc_ref)
				else:
					zone_manager.move_to_exile(rc_ref)
			)
		elif gy_owner != local_player_id and can_pay_and_drain_cost(rec_cost, gy_owner):
			zone_manager.move_to_hand(rc_ref)
		else:
			zone_manager.move_to_exile(rc_ref)

func turn_card_face_up(card_node: Node3D) -> void:
	if not is_instance_valid(card_node) or not bool(card_node.get("is_face_down")): return
	var was_mega: bool = card_node.has_meta("cast_megamorph") and bool(card_node.get_meta("cast_megamorph"))
	if card_node.has_meta("cast_face_down_morph"): card_node.remove_meta("cast_face_down_morph")
	if card_node.has_meta("cast_megamorph"): card_node.remove_meta("cast_megamorph")
	if card_node.has_meta("cast_disguise"): card_node.remove_meta("cast_disguise")
	if card_node.has_meta("granted_ward_cost"): card_node.remove_meta("granted_ward_cost")
	if card_node.has_method("set_face_down"): card_node.set_face_down(false)
	if was_mega and card_node.has_method("modify_counters"): card_node.modify_counters(1)
	EventBus.play_sfx("flip")
	zone_manager.update_battlefield_positions(true)
	run_state_based_actions()
	check_and_queue_triggers("FACE_UP", card_node)
	sync_network_state()

func _can_activate_ninjutsu(card_node: Node3D, pid: int) -> bool:
	if not is_instance_valid(card_node) or not ("parsed_abilities" in card_node): return false
	var n_cost: String = str(card_node.parsed_abilities.get("kw_costs", {}).get("ninjutsu", ""))
	if n_cost.is_empty(): return false
	if not turn_manager or not turn_manager.holds_priority(pid): return false
	if _get_unblocked_attackers(pid).is_empty(): return false
	return can_player_potentially_afford(n_cost, pid)

func _activate_ninjutsu(card_node: Node3D, pid: int) -> void:
	var n_cost: String = str(card_node.parsed_abilities.get("kw_costs", {}).get("ninjutsu", ""))
	var unblocked: Array[Node3D] = _get_unblocked_attackers(pid)
	if n_cost.is_empty() or unblocked.is_empty(): return
	var do_ninjutsu := func(atk_bounce: Node3D):
		if not is_instance_valid(card_node) or not is_instance_valid(atk_bounce): return
		if not can_pay_and_drain_cost(n_cost, pid, {"is_activated": true}): return
		var tgt_pid: int = int(atk_bounce.get("attacking_target_player_id"))
		var tgt_pw: Variant = atk_bounce.get_meta("attacking_target_planeswalker") if atk_bounce.has_meta("attacking_target_planeswalker") else null
		zone_manager.move_to_hand(atk_bounce)
		hand_cards.erase(card_node)
		zone_manager.update_hand_positions(true)
		zone_manager.move_to_battlefield_from_zone(card_node, pid, true)
		card_node.is_tapped = true
		card_node.rotation_degrees.y = -90.0
		card_node.set("is_attacking", true)
		card_node.set("attacking_target_player_id", tgt_pid)
		if tgt_pw != null: card_node.set_meta("attacking_target_planeswalker", tgt_pw)
		if card_node.has_method("set_combat_status"): card_node.set_combat_status("ATK -> P%d" % tgt_pid)
		card_node.refresh_visual_status()
		zone_manager.update_battlefield_positions(true)
		sync_network_state()
	if unblocked.size() == 1 or not (hud_manager and hud_manager.has_method("open_choice_popup")):
		do_ninjutsu.call(unblocked[0])
	else:
		var opts: Array[String] = []
		for ua in unblocked:
			opts.append("%s (%d/%d)" % [str(ua.card_data.get("name", "Attacker")), int(ua.dynamic_power), int(ua.dynamic_toughness)])
		hud_manager.open_choice_popup("NINJUTSU — RETURN UNBLOCKED ATTACKER", opts, func(idx: int):
			if idx >= 0 and idx < unblocked.size(): do_ninjutsu.call(unblocked[idx])
		)

func _cast_card_face(card_node: Node3D, face_index: int, is_fuse: bool) -> void:
	card_node.active_face_index = face_index
	card_node.is_fused_cast = is_fuse
	if card_node.has_method("_apply_face_texture"): card_node._apply_face_texture()
	if card_node.has_method("refresh_visual_status"): card_node.refresh_visual_status()

	var type_line := MagicRules.get_card_type_line(card_node.card_data, face_index).to_lower()
	var oracle_lower := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_index)).to_lower()
	var is_land := "land" in type_line
	var is_instant := MagicRules.can_cast_at_instant_speed(card_node.card_data, face_index, local_player_id, self)

	if (card_node in command_zone_cards) and not card_node.has_meta("is_commander") and "parsed_abilities" in card_node and not str(card_node.parsed_abilities.get("companion_text", "")).is_empty():
		if turn_manager and turn_manager.can_act_sorcery_speed(local_player_id) and can_player_potentially_afford("{3}", local_player_id) and hud_manager and hud_manager.has_method("open_choice_popup"):
			hud_manager.open_choice_popup("COMPANION — %s" % str(card_node.card_data.get("name", "Companion")).to_upper(), ["Put into Hand ({3} — Sorcery)", "Cancel"], func(ci_c: int):
				if ci_c == 0 and is_instance_valid(card_node) and can_pay_and_drain_cost("{3}", local_player_id, {"is_activated": true}):
					command_zone_cards.erase(card_node)
					zone_manager.move_to_hand(card_node)
					zone_manager.update_zone_counters()
			)
		return
	if not is_land and bool(player_epic_locked.get(local_player_id, false)):
		if hud_manager and hud_manager.has_method("show_toast"):
			hud_manager.show_toast("You can't cast spells for the rest of the game (Epic)!", Color(0.95, 0.42, 0.32, 1.0))
		return
	if (card_node in hand_cards) and "parsed_abilities" in card_node and turn_manager and turn_manager.current_turn_phase == TurnManager.TurnPhase.UPKEEP and turn_manager.active_player_id == local_player_id and turn_manager.holds_priority(local_player_id):
		var fc_c_str: String = str(card_node.parsed_abilities.get("forecast_cost", ""))
		var fc_eff_str: String = str(card_node.parsed_abilities.get("forecast_effect", ""))
		var fc_turn_k: String = "forecast_used_" + str(turn_manager.turn_number)
		if not fc_c_str.is_empty() and not card_node.has_meta(fc_turn_k) and can_player_potentially_afford(fc_c_str, local_player_id) and hud_manager and hud_manager.has_method("open_choice_popup"):
			hud_manager.open_choice_popup("FORECAST — %s" % str(card_node.card_data.get("name", "Card")).to_upper(), ["Activate Forecast (%s): %s" % [fc_c_str, fc_eff_str], "Cancel"], func(fi: int):
				if fi == 0 and is_instance_valid(card_node) and can_pay_and_drain_cost(fc_c_str, local_player_id, {"is_activated": true}):
					card_node.set_meta(fc_turn_k, true)
					_push_ability_to_stack(card_node, {"effect_raw": fc_eff_str, "target_requirement": OracleParser.extract_target_requirement(fc_eff_str)}, "Forecast")
			)
			return
	if not is_land and (card_node in hand_cards) and _can_activate_ninjutsu(card_node, local_player_id):
		if hud_manager and hud_manager.has_method("open_choice_popup"):
			var n_c_str: String = str(card_node.parsed_abilities.get("kw_costs", {}).get("ninjutsu", ""))
			hud_manager.open_choice_popup(str(card_node.card_data.get("name", "Ninja")).to_upper(), ["Activate Ninjutsu (%s)" % n_c_str, "Cancel"], func(ni: int):
				if ni == 0: _activate_ninjutsu(card_node, local_player_id)
			)
			return
	if is_land:
		if not turn_manager.can_act_sorcery_speed(local_player_id) or land_played_this_turn: return
		land_played_this_turn = true
		graveyard_stack.erase(card_node); exile_stack.erase(card_node); hand_cards.erase(card_node)
		zone_manager.update_hand_positions(true)

		var global_trans := card_node.global_transform
		card_node.reparent(self, true)
		card_node.global_transform = global_trans
		connect_card_signals(card_node)
		card_node.is_on_battlefield = true
		if card_node.collision_shape: card_node.collision_shape.disabled = false
		_apply_etb_tapped_replacement(card_node, face_index)
		_apply_etb_choice_replacements(card_node, face_index)

		battlefield_lands.append(card_node)
		EventBus.notify_etb(card_node, "Hand")
		check_and_queue_triggers("ETB", card_node)
		zone_manager.update_battlefield_positions(true)
		run_state_based_actions()
		sync_network_state()
	else:
		if has_split_second_on_stack(): return
		var can_sneak_cast: bool = _can_cast_via_sneak(card_node, face_index, local_player_id)
		var off_t: String = str(card_node.parsed_abilities.get("offering_type", "")) if "parsed_abilities" in card_node else ""
		var has_off_sac := false
		if not off_t.is_empty():
			for op_c in battlefield_non_lands + battlefield_lands:
				if is_instance_valid(op_c) and op_c.is_on_battlefield and get_card_controller_id(op_c) == local_player_id and off_t in MagicRules.get_card_type_line(op_c.card_data).to_lower():
					has_off_sac = true; break
		if not is_instant and not can_sneak_cast and not has_off_sac and not turn_manager.can_act_sorcery_speed(local_player_id): return
		if (is_instant or can_sneak_cast or has_off_sac) and not turn_manager.holds_priority(local_player_id): return
		var mana_cost := ""
		if is_fuse and MagicRules.has_multiple_faces(card_node.card_data):
			mana_cost = str(MagicRules.get_card_attribute(card_node.card_data, "mana_cost", "", 0)) + str(MagicRules.get_card_attribute(card_node.card_data, "mana_cost", "", 1))
		elif card_node in command_zone_cards:
			mana_cost = get_taxed_mana_cost(card_node)
		else:
			mana_cost = str(MagicRules.get_card_attribute(card_node.card_data, "mana_cost", "", face_index))
		var static_alt_opts := ContinuousEffectsEngine.get_alternative_cast_options(card_node.card_data, local_player_id, battlefield_lands, battlefield_non_lands, card_node in hand_cards)
		var is_free_alt_cast := (card_node.has_meta("cast_without_paying_mana_cost") and bool(card_node.get_meta("cast_without_paying_mana_cost"))) or (("if you control a commander, you may cast this spell without paying its mana cost" in oracle_lower) and has_controlled_commander(local_player_id)) or not static_alt_opts.is_empty()
		if mana_cost.strip_edges().is_empty() and not is_free_alt_cast and not can_sneak_cast:
			if hud_manager and hud_manager.has_method("show_toast"):
				hud_manager.show_toast("Cannot cast %s normally — no mana cost" % str(MagicRules.get_card_attribute(card_node.card_data, "name", "Spell", face_index)), Color(0.98, 0.45, 0.30, 1.0))
			return

		var parsed_face: Dictionary = OracleParser.parse_oracle_text(str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_index)))
		var face_name := str(MagicRules.get_card_attribute(card_node.card_data, "name", "SPELL", face_index))
		var modal_info: Dictionary = parsed_face.get("modal", {})
		var is_modal_spell: bool = int(modal_info.get("count", 0)) > 0 and not (modal_info.get("modes", []) as Array).is_empty()
		var needs_cast_target := ("instant" in type_line or "sorcery" in type_line or "aura" in type_line) and not is_modal_spell
		var req_cnt := OracleParser.count_required_targets(oracle_lower) if needs_cast_target else 0
		if req_cnt > 0:
			var req_str := OracleParser.extract_target_requirement(oracle_lower)
			if not req_str.is_empty():
				var avail_cnt := MagicRules.count_legal_targets(req_str, local_player_id, self, card_node)
				if avail_cnt < req_cnt:
					if hud_manager and hud_manager.has_method("show_toast"):
						hud_manager.show_toast("Cannot cast %s — not enough legal targets (%d needed)" % [face_name, req_cnt])
					return
		var add_cost: Dictionary = parsed_face.get("additional_cost", {})

		var step_pay_and_push = func(raw_mana_cost: String, sac_node: Node3D, add_discard_amt: int, add_life_amt: int):
			if not is_instant and not (card_node.has_meta("cast_sneak") and bool(card_node.get_meta("cast_sneak"))) and not turn_manager.can_act_sorcery_speed(local_player_id): return
			var ol_cmdr_free := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_index)).to_lower()
			var is_cmdr_free_cast: bool = ("if you control a commander, you may cast this spell without paying its mana cost" in ol_cmdr_free) and has_controlled_commander(local_player_id)
			if is_cmdr_free_cast or (card_node.has_meta("cast_without_paying_mana_cost") and bool(card_node.get_meta("cast_without_paying_mana_cost"))):
				# CR 118.9a: Alternative costs are mutually exclusive
				if card_node.has_meta("cast_overload"): card_node.remove_meta("cast_overload")
				if card_node.has_meta("cast_bestow"): card_node.remove_meta("cast_bestow")
				if card_node.has_meta("cast_sneak"): card_node.remove_meta("cast_sneak")
			var cast_inc := ContinuousEffectsEngine.get_cost_increase(card_node.card_data, local_player_id, battlefield_lands, battlefield_non_lands)
			var net_red_cast := ContinuousEffectsEngine.get_cost_reduction(card_node.card_data, local_player_id, battlefield_lands, battlefield_non_lands) - cast_inc
			var final_mana_cost := "{0}" if is_cmdr_free_cast else ContinuousEffectsEngine.apply_cost_reduction(raw_mana_cost, net_red_cast)
			var alt_cands := ContinuousEffectsEngine.get_alternative_cast_options(card_node.card_data, local_player_id, battlefield_lands, battlefield_non_lands, card_node in hand_cards)
			var awk_cost_c: String = str(parsed_face.get("kw_costs", {}).get("awaken", ""))
			var awk_num_c: int = int(parsed_face.get("kw_numbers", {}).get("awaken", 0))
			if not awk_cost_c.is_empty() and awk_num_c > 0:
				alt_cands.append({"label": "Awaken %d (%s)" % [awk_num_c, awk_cost_c], "cost": awk_cost_c, "tag": "cast_awaken", "awaken_n": awk_num_c})
			var mtmte_c: String = str(parsed_face.get("kw_costs", {}).get("more than meets the eye", ""))
			if not mtmte_c.is_empty() and MagicRules.has_multiple_faces(card_node.card_data):
				alt_cands.append({"label": "More Than Meets the Eye — Converted (%s)" % mtmte_c, "cost": mtmte_c, "tag": "cast_converted"})
			var mut_cost_c: String = str(parsed_face.get("kw_costs", {}).get("mutate", ""))
			if not mut_cost_c.is_empty():
				for mu_cr in battlefield_non_lands:
					if is_instance_valid(mu_cr) and mu_cr.is_on_battlefield and get_card_controller_id(mu_cr) == local_player_id and MagicRules.is_creature(mu_cr.card_data, 0, mu_cr) and not ("human" in MagicRules.get_card_type_line(mu_cr.card_data).to_lower()):
						alt_cands.append({"label": "Mutate onto %s (%s)" % [str(mu_cr.card_data.get("name", "Creature")), mut_cost_c], "cost": mut_cost_c, "tag": "cast_mutate", "mutate_target": mu_cr})
						break
			var emg_cost_c: String = str(parsed_face.get("emerge_cost", ""))
			if not emg_cost_c.is_empty():
				for em_cr in battlefield_non_lands:
					if is_instance_valid(em_cr) and em_cr.is_on_battlefield and get_card_controller_id(em_cr) == local_player_id and MagicRules.is_creature(em_cr.card_data, 0, em_cr):
						var em_mv: int = int(round(float(em_cr.card_data.get("cmc", 0.0))))
						var red_em: String = ContinuousEffectsEngine.apply_cost_reduction(emg_cost_c, em_mv)
						alt_cands.append({"label": "Emerge (Sac %s, Pay %s)" % [str(em_cr.card_data.get("name", "Creature")), red_em], "cost": red_em, "tag": "cast_emerge", "sac_card": em_cr})
						break
			var fr_cost_c: String = str(parsed_face.get("freerunning_cost", ""))
			if not fr_cost_c.is_empty() and bool(combat_damage_assassin_or_cmdr.get(local_player_id, false)):
				alt_cands.append({"label": "Freerunning (%s)" % fr_cost_c, "cost": fr_cost_c, "tag": "cast_freerunning"})
			var prw_cost: String = str(parsed_face.get("prowl_cost", ""))
			if not prw_cost.is_empty():
				var dmg_subs: Array = combat_damage_subtypes_by_player.get(local_player_id, [])
				var prw_ok: bool = ("*" in dmg_subs)
				if not prw_ok and not dmg_subs.is_empty():
					var c_tl_p := MagicRules.get_card_type_line(card_node.card_data, face_index).to_lower()
					for ds in dmg_subs:
						if str(ds) in c_tl_p: prw_ok = true; break
				if prw_ok:
					alt_cands.append({"label": "Prowl (%s)" % prw_cost, "cost": prw_cost, "tag": "cast_prowl"})
			var off_type_c: String = str(parsed_face.get("offering_type", ""))
			if not off_type_c.is_empty():
				for op_c2 in battlefield_non_lands + battlefield_lands:
					if is_instance_valid(op_c2) and op_c2.is_on_battlefield and get_card_controller_id(op_c2) == local_player_id and off_type_c in MagicRules.get_card_type_line(op_c2.card_data).to_lower():
						var sac_mc: String = str(MagicRules.get_card_attribute(op_c2.card_data, "mana_cost", ""))
						var red_off_c: String = ContinuousEffectsEngine.apply_offering_cost_reduction(final_mana_cost, sac_mc)
						alt_cands.append({"label": "Offering (Sacrifice %s, Pay %s)" % [str(op_c2.card_data.get("name", off_type_c)), red_off_c], "cost": red_off_c, "tag": "cast_offering", "sac_card": op_c2})
						break
			if not is_cmdr_free_cast and not alt_cands.is_empty() and not card_node.has_meta("_alt_cost_chosen") and hud_manager and hud_manager.has_method("open_choice_popup"):
				var ch_labels: Array = ["Normal Cost (%s)" % (final_mana_cost if not final_mana_cost.is_empty() else "Unpayable")]
				var ch_costs: Array[String] = [final_mana_cost]
				var cmd_tax_c := int(commander_cast_counts.get(card_node, 0)) * 2 if (card_node in command_zone_cards) else 0
				for ac in alt_cands:
					var eff_ac := ContinuousEffectsEngine.apply_cost_reduction(str(ac.get("cost", "{0}")), -(cast_inc + cmd_tax_c))
					ch_labels.append(str(ac.get("label", "Pay {0}")))
					ch_costs.append(eff_ac)
				hud_manager.open_choice_popup("CHOOSE CASTING COST — %s" % face_name, ch_labels, func(ac_idx: int):
					if ac_idx < 0 or ac_idx >= ch_costs.size(): return
					var picked_c := ch_costs[ac_idx]
					if picked_c.is_empty(): return
					card_node.set_meta("_alt_cost_chosen", picked_c)
					if ac_idx > 0:
						if card_node.has_meta("cast_overload"): card_node.remove_meta("cast_overload")
						if card_node.has_meta("cast_bestow"): card_node.remove_meta("cast_bestow")
						if card_node.has_meta("cast_sneak"): card_node.remove_meta("cast_sneak")
					var _self_ref := card_node
					if not is_instant and not turn_manager.can_act_sorcery_speed(local_player_id):
						_self_ref.remove_meta("_alt_cost_chosen"); return
					var pay_ctx := {"type_line": type_line, "is_commander": _self_ref in command_zone_cards, "is_activated": false, "is_multicolored": _self_ref.card_data.get("colors", []).size() > 1}
					if not can_pay_and_drain_cost(picked_c, local_player_id, pay_ctx):
						_self_ref.remove_meta("_alt_cost_chosen")
						if _self_ref.has_meta("chosen_target"): _self_ref.remove_meta("chosen_target")
						return
					_self_ref.set_meta("colors_spent_to_cast", last_mana_colors_spent.duplicate())
					_self_ref.set_meta("mana_spent_to_cast", last_mana_spent_amount)
					if last_phyrexian_life_paid > 0: _self_ref.set_meta("phyrexian_life_paid_count", int(last_phyrexian_life_paid / 2))
					_self_ref.remove_meta("_alt_cost_chosen")
					if ac_idx > 0:
						var chosen_ac: Dictionary = alt_cands[ac_idx - 1]
						var ac_tag: String = str(chosen_ac.get("tag", ""))
						if ac_tag in ["cast_morph", "cast_megamorph", "cast_disguise"]:
							_self_ref.set_meta("cast_face_down_morph", true)
							if ac_tag == "cast_megamorph": _self_ref.set_meta("cast_megamorph", true)
							elif ac_tag == "cast_disguise":
								_self_ref.set_meta("cast_disguise", true)
								_self_ref.set_meta("granted_ward_cost", "{2}")
							if _self_ref.has_method("set_face_down"): _self_ref.set_face_down(true)
						if ac_tag == "cast_converted" and MagicRules.has_multiple_faces(_self_ref.card_data):
							_self_ref.active_face_index = 1
							if _self_ref.has_method("_apply_face_texture"): _self_ref._apply_face_texture()
						elif ac_tag == "cast_mutate":
							var mut_tgt_n: Variant = chosen_ac.get("mutate_target", null)
							if mut_tgt_n is Node3D and is_instance_valid(mut_tgt_n):
								_self_ref.set_meta("cast_mutate_target", mut_tgt_n)
						elif ac_tag == "cast_awaken":
							_self_ref.set_meta("cast_awaken_n", int(chosen_ac.get("awaken_n", 0)))
						elif ac_tag == "cast_emerge":
							var emg_sac_n: Variant = chosen_ac.get("sac_card", null)
							if emg_sac_n is Node3D and is_instance_valid(emg_sac_n):
								zone_manager.move_to_graveyard(emg_sac_n as Node3D)
						elif ac_tag == "cast_offering":
							var off_sac_n: Variant = chosen_ac.get("sac_card", null)
							if off_sac_n is Node3D and is_instance_valid(off_sac_n):
								zone_manager.move_to_graveyard(off_sac_n as Node3D)
					if sac_node != null and is_instance_valid(sac_node): zone_manager.move_to_graveyard(sac_node)
					if add_life_amt > 0: modify_life(local_player_id, -add_life_amt)
					if _self_ref in command_zone_cards:
						commander_cast_counts[_self_ref] = int(commander_cast_counts.get(_self_ref, 0)) + 1
						var op_st1 := 0
						for bk in commander_mana_bonus_pool.keys():
							var avail_b: int = int(commander_mana_bonus_pool.get(bk, 0))
							var rem_b: int = int(mana_pool.get(bk, 0))
							if avail_b > rem_b:
								op_st1 += (avail_b - rem_b)
								commander_mana_bonus_pool[bk] = rem_b
						if op_st1 > 0: _self_ref.set_meta("opal_palace_bonus_stacks", op_st1)
						zone_manager.update_commander_tax_counter()
					if _self_ref in hand_cards: _self_ref.set_meta("cast_from_hand", true)
					exile_stack.erase(_self_ref)
					zone_manager.move_to_stack(_self_ref)
					if add_discard_amt > 0: hud_manager.open_discard_choice(add_discard_amt)
					sync_network_state()
				)
				return
			if add_life_amt > 0 and int(player_life.get(local_player_id, 0)) <= add_life_amt:
				return
			if card_node.has_method("has_keyword") and bool(card_node.has_keyword("assist")):
				for ap_id in [2, 3, 4]:
					if not is_player_eliminated(ap_id) and can_pay_and_drain_cost("{1}", ap_id):
						final_mana_cost = ContinuousEffectsEngine.apply_cost_reduction(final_mana_cost, 1)
						break
			if not can_pay_and_drain_cost(final_mana_cost, local_player_id, {"type_line": type_line, "is_commander": card_node in command_zone_cards, "is_activated": false, "is_multicolored": card_node.card_data.get("colors", []).size() > 1}):
				if card_node.has_meta("chosen_target"): card_node.remove_meta("chosen_target")
				return
			card_node.set_meta("colors_spent_to_cast", last_mana_colors_spent.duplicate())
			card_node.set_meta("mana_spent_to_cast", last_mana_spent_amount)
			var tw_n: int = int(parsed_face.get("kw_numbers", {}).get("teamwork", 0))
			if tw_n > 0 and hud_manager and hud_manager.has_method("open_choice_popup"):
				var tw_cands: Array[Node3D] = []
				var tw_pow := 0
				for twc in battlefield_non_lands:
					if is_instance_valid(twc) and twc.is_on_battlefield and get_card_controller_id(twc) == local_player_id and MagicRules.is_creature(twc.card_data, 0, twc) and not twc.is_tapped:
						tw_cands.append(twc)
						tw_pow += maxi(0, int(twc.dynamic_power))
				if tw_pow >= tw_n:
					var tw_ref := card_node
					hud_manager.open_choice_popup("TEAMWORK %d" % tw_n, ["Tap Creatures (Total Power >= %d)" % tw_n, "Decline"], func(twi: int):
						if twi == 0 and is_instance_valid(tw_ref):
							var acc_p := 0
							for tc_n in tw_cands:
								if is_instance_valid(tc_n) and not tc_n.is_tapped:
									tc_n.toggle_tap(); acc_p += maxi(0, int(tc_n.dynamic_power))
									if acc_p >= tw_n: break
							tw_ref.set_meta("used_teamwork", true)
							zone_manager.update_battlefield_positions(true)
					)
			if last_phyrexian_life_paid > 0: card_node.set_meta("phyrexian_life_paid_count", int(last_phyrexian_life_paid / 2))
			if ("instant" in type_line or "sorcery" in type_line) and hud_manager and hud_manager.has_method("open_choice_popup"):
				for sp_hc in hand_cards:
					if not is_instance_valid(sp_hc) or sp_hc == card_node or not ("parsed_abilities" in sp_hc): continue
					var sp_c_str: String = str(sp_hc.parsed_abilities.get("kw_costs", {}).get("splice", ""))
					var sp_t_req: String = str(sp_hc.parsed_abilities.get("splice_type", ""))
					if sp_c_str.is_empty(): continue
					var sp_type_ok: bool = (sp_t_req.is_empty()) or (sp_t_req in type_line) or ("instant or sorcery" in sp_t_req and ("instant" in type_line or "sorcery" in type_line))
					if sp_type_ok and can_player_potentially_afford(sp_c_str, local_player_id):
						var sp_name: String = str(sp_hc.card_data.get("name", "Card"))
						var sp_ol: String = str(MagicRules.get_card_attribute(sp_hc.card_data, "oracle_text", ""))
						var sp_clean_lines: Array[String] = []
						for sl in sp_ol.split("\n"):
							if not sl.to_lower().strip_edges().begins_with("splice"):
								sp_clean_lines.append(sl)
						var sp_eff_txt: String = "\n".join(sp_clean_lines)
						var sp_host_ref := card_node
						hud_manager.open_choice_popup("SPLICE %s (%s)?" % [sp_name.to_upper(), sp_c_str], ["Splice (%s)" % sp_c_str, "Do Not Splice"], func(si: int):
							if si == 0 and is_instance_valid(sp_host_ref) and can_pay_and_drain_cost(sp_c_str, local_player_id, {"is_activated": false}):
								var arr_s: Array = sp_host_ref.get_meta("spliced_oracle_texts") if sp_host_ref.has_meta("spliced_oracle_texts") else []
								arr_s.append(sp_eff_txt)
								sp_host_ref.set_meta("spliced_oracle_texts", arr_s)
						)
						break
			if sac_node != null and is_instance_valid(sac_node):
				zone_manager.move_to_graveyard(sac_node)
			if add_life_amt > 0:
				modify_life(local_player_id, -add_life_amt)
			if card_node in command_zone_cards:
				commander_cast_counts[card_node] = int(commander_cast_counts.get(card_node, 0)) + 1
				var op_st2 := 0
				for bk in commander_mana_bonus_pool.keys():
					var avail_b: int = int(commander_mana_bonus_pool.get(bk, 0))
					var rem_b: int = int(mana_pool.get(bk, 0))
					if avail_b > rem_b:
						op_st2 += (avail_b - rem_b)
						commander_mana_bonus_pool[bk] = rem_b
				if op_st2 > 0: card_node.set_meta("opal_palace_bonus_stacks", op_st2)
				zone_manager.update_commander_tax_counter()
			if card_node in hand_cards:
				card_node.set_meta("cast_from_hand", true)
			exile_stack.erase(card_node)
			zone_manager.move_to_stack(card_node)
			if add_discard_amt > 0:
				hud_manager.open_discard_choice(add_discard_amt)
			sync_network_state()

		var step_targeting = func(final_mana_cost: String, effect_scope_lower: String, sac_node: Node3D, add_discard_amt: int, add_life_amt: int):
			var is_aura_spell := MagicRules.is_aura(card_node.card_data, face_index) or (card_node.has_meta("cast_bestow") and bool(card_node.get_meta("cast_bestow")))
			var is_inst_or_sorc := ("instant" in type_line or "sorcery" in type_line)
			var needs_spell_target := is_aura_spell or (is_inst_or_sorc and ("target" in effect_scope_lower or (is_fuse and "target" in str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", 1)).to_lower())))
			if needs_spell_target:
				var req: String = str(card_node.parsed_abilities.get("enchant_target", "creature")) if is_aura_spell else OracleParser.extract_target_requirement(effect_scope_lower)
				var mode_req_cnt := OracleParser.count_required_targets(effect_scope_lower) if not is_aura_spell else 1
				if mode_req_cnt > 0 and not req.is_empty():
					var mode_avail := MagicRules.count_legal_targets(req, local_player_id, self, card_node)
					if mode_avail < mode_req_cnt:
						if hud_manager and hud_manager.has_method("show_toast"):
							hud_manager.show_toast("Cannot cast %s — not enough legal targets (%d needed)" % [face_name, mode_req_cnt])
						return
				if not is_aura_spell and req_cnt > 0 and not req.is_empty() and MagicRules.count_legal_targets(req, local_player_id, self, card_node) < req_cnt:
					if hud_manager: hud_manager.show_toast("No legal targets for %s" % face_name, Color(0.98, 0.35, 0.30, 1.0))
					return
				hud_manager.start_generic_targeting("SELECT TARGET (%s) FOR %s" % [req.to_upper() if not req.is_empty() else "ANY", face_name], func(chosen_target):
					card_node.set_meta("chosen_target", chosen_target)
					card_node.set_meta("target_requirement", req)
					step_pay_and_push.call(final_mana_cost, sac_node, add_discard_amt, add_life_amt)
				, req, card_node)
			else:
				step_pay_and_push.call(final_mana_cost, sac_node, add_discard_amt, add_life_amt)

		var step_additional_cost = func(final_mana_cost: String, effect_scope_lower: String):
			var ac_type := str(add_cost.get("type", ""))
			var ac_tgt := str(add_cost.get("target", ""))
			var ac_amt := int(add_cost.get("amount", 0))
			if ac_type == "sacrifice":
				var sac_req := "%s you control" % ac_tgt
				var has_sac := false
				for p in battlefield_lands + battlefield_non_lands:
					if MagicRules.is_legal_target(p, sac_req, local_player_id, card_node):
						has_sac = true; break
				if not has_sac: return
				hud_manager.start_generic_targeting("SACRIFICE A %s (Additional Cost)" % ac_tgt.to_upper(), func(sac_target):
					step_targeting.call(final_mana_cost, effect_scope_lower, sac_target, 0, 0)
				, sac_req, card_node)
			elif ac_type == "discard":
				var avail_hand := hand_cards.size() - (1 if card_node in hand_cards else 0)
				if avail_hand < ac_amt: return
				step_targeting.call(final_mana_cost, effect_scope_lower, null, ac_amt, 0)
			elif ac_type == "pay_life":
				step_targeting.call(final_mana_cost, effect_scope_lower, null, 0, ac_amt)
			else:
				step_targeting.call(final_mana_cost, effect_scope_lower, null, 0, 0)

		var step_convoke_delve = func(cur_cost: String, effect_scope_lower: String, next_fn: Callable):
			var has_conv: bool = card_node.has_method("has_keyword") and bool(card_node.has_keyword("convoke"))
			var has_imp: bool = card_node.has_method("has_keyword") and bool(card_node.has_keyword("improvise"))
			var has_delve: bool = card_node.has_method("has_keyword") and bool(card_node.has_keyword("delve"))
			if has_conv or has_imp or has_delve:
				var helpers: Array[Node3D] = []
				if has_conv:
					for cr in battlefield_non_lands:
						if is_instance_valid(cr) and not cr.is_tapped and get_card_controller_id(cr) == local_player_id and MagicRules.is_creature(cr.card_data, 0, cr):
							helpers.append(cr)
				if has_imp:
					for ar in battlefield_non_lands + battlefield_lands:
						if is_instance_valid(ar) and not ar.is_tapped and get_card_controller_id(ar) == local_player_id and "artifact" in MagicRules.get_card_type_line(ar.card_data).to_lower() and not (ar in helpers):
							helpers.append(ar)
				var max_delve: int = graveyard_stack.size() if has_delve else 0
				var max_red: int = helpers.size() + max_delve
				if max_red > 0:
					var kw_nm := "Convoke" if has_conv else ("Improvise" if has_imp else "Delve")
					hud_manager.open_choice_popup("%s — REDUCE COST?" % kw_nm.to_upper(), ["Pay Normally (%s)" % cur_cost, "Use %s (Up to %d)" % [kw_nm, max_red]], func(ri: int):
						if ri == 0:
							next_fn.call(cur_cost, effect_scope_lower)
						else:
							var used := 0
							for h in helpers:
								if is_instance_valid(h) and not h.is_tapped:
									h.toggle_tap(); used += 1
							for _di in range(max_delve):
								if not graveyard_stack.is_empty():
									zone_manager.move_to_exile(graveyard_stack.pop_back()); used += 1
							var red_c := ContinuousEffectsEngine.apply_cost_reduction(cur_cost, used)
							next_fn.call(red_c, effect_scope_lower)
					)
					return
			next_fn.call(cur_cost, effect_scope_lower)

		var step_x_cost = func(cur_cost: String, effect_scope_lower: String):
			step_convoke_delve.call(cur_cost, effect_scope_lower, func(adj_cost: String, adj_scope: String):
				var x_count := OracleParser.count_x_in_mana_cost(adj_cost)
				if x_count > 0:
					var max_x := get_max_available_x(adj_cost, local_player_id)
					hud_manager.open_x_stepper_popup(face_name, adj_cost, max_x, func(chosen_x: int):
						card_node.set_meta("chosen_x", chosen_x)
						var resolved_cost := adj_cost.replace("{X}", "").replace("{x}", "")
						if chosen_x * x_count > 0:
							resolved_cost = "{%d}%s" % [chosen_x * x_count, resolved_cost]
						step_additional_cost.call(resolved_cost, adj_scope)
					)
				else:
					step_additional_cost.call(adj_cost, adj_scope)
			)

		var step_optional_additional_costs = func(base_cost: String, effect_scope_lower: String):
			var kicker_c: String = str(parsed_face.get("kicker_cost", ""))
			var multi_c: String = str(parsed_face.get("multikicker_cost", ""))
			var rep_c: String = str(parsed_face.get("replicate_cost", ""))
			var buy_c: String = str(parsed_face.get("buyback_cost", ""))
			var sq_c: String = str(parsed_face.get("squad_cost", ""))
			var off_c: String = str(parsed_face.get("offspring_cost", ""))
			var step_lbl := ""
			var step_cost := ""
			var step_meta := ""
			if not multi_c.is_empty(): step_lbl = "Multikicker"; step_cost = multi_c; step_meta = "kicked_count"
			elif not rep_c.is_empty(): step_lbl = "Replicate"; step_cost = rep_c; step_meta = "replicate_count"
			elif not sq_c.is_empty(): step_lbl = "Squad"; step_cost = sq_c; step_meta = "squad_count"
			if not step_lbl.is_empty():
				var max_t: int = get_max_available_x(base_cost + "{X}", local_player_id)
				if max_t > 0:
					hud_manager.open_x_stepper_popup("%s — %s (%s)" % [face_name, step_lbl, step_cost], base_cost, max_t, func(n_times: int):
						card_node.set_meta(step_meta, n_times)
						if step_meta == "kicked_count": card_node.set_meta("was_kicked", n_times > 0)
						var comb := OracleParser.combine_mana_costs(base_cost, OracleParser.multiply_mana_cost(step_cost, n_times))
						step_x_cost.call(comb, effect_scope_lower)
					)
					return
			var single_opts: Array[String] = ["Cast Without Extra Cost (%s)" % base_cost]
			var single_meta: Array[Dictionary] = [{"cost": base_cost, "meta": ""}]
			if not kicker_c.is_empty():
				var kc := OracleParser.combine_mana_costs(base_cost, kicker_c)
				if can_player_potentially_afford(kc, local_player_id):
					single_opts.append("Pay Kicker (+%s → %s)" % [kicker_c, kc])
					single_meta.append({"cost": kc, "meta": "was_kicked"})
			if not buy_c.is_empty():
				var bc := OracleParser.combine_mana_costs(base_cost, buy_c)
				if can_player_potentially_afford(bc, local_player_id):
					single_opts.append("Pay Buyback (+%s → %s)" % [buy_c, bc])
					single_meta.append({"cost": bc, "meta": "cast_buyback"})
			if not off_c.is_empty():
				var oc := OracleParser.combine_mana_costs(base_cost, off_c)
				if can_player_potentially_afford(oc, local_player_id):
					single_opts.append("Pay Offspring (+%s → %s)" % [off_c, oc])
					single_meta.append({"cost": oc, "meta": "cast_offspring"})
			if single_opts.size() > 1:
				hud_manager.open_choice_popup("ADDITIONAL COST — " + face_name, single_opts, func(c_idx: int):
					var pick: Dictionary = single_meta[c_idx]
					if not str(pick["meta"]).is_empty():
						card_node.set_meta(str(pick["meta"]), true)
					step_x_cost.call(str(pick["cost"]), effect_scope_lower)
				)
			else:
				step_x_cost.call(base_cost, effect_scope_lower)

		var step_alternative_costs = func(effect_scope_lower: String):
			var alt_labels: Array[String] = ["Normal Cost (%s)" % mana_cost]
			var alt_entries: Array[Dictionary] = [{"cost": mana_cost, "meta": "", "scope": effect_scope_lower}]
			var alt_defs := [
				["Overload", str(parsed_face.get("overload_cost", "")), "cast_overload"],
				["Cleave", str(parsed_face.get("cleave_cost", "")), "cast_cleave"],
				["Evoke", str(parsed_face.get("evoke_cost", "")), "cast_evoke"],
				["Dash", str(parsed_face.get("dash_cost", "")), "cast_dash"],
				["Blitz", str(parsed_face.get("blitz_cost", "")), "cast_blitz"],
				["Bestow", str(parsed_face.get("bestow_cost", "")), "cast_bestow"],
				["Prototype", str(parsed_face.get("prototype_cost", "")), "cast_prototype"],
				["Impending", str(parsed_face.get("impending_cost", "")), "cast_impending"]
			]
			if spells_cast_this_turn > 0 and not str(parsed_face.get("surge_cost", "")).is_empty():
				alt_defs.append(["Surge", str(parsed_face.get("surge_cost", "")), "cast_surge"])
			if opponents_lost_life_this_turn and not str(parsed_face.get("spectacle_cost", "")).is_empty():
				alt_defs.append(["Spectacle", str(parsed_face.get("spectacle_cost", "")), "cast_spectacle"])
			if can_sneak_cast:
				alt_defs.append(["Sneak (+ Return Unblocked Attacker)", str(parsed_face.get("kw_costs", {}).get("sneak", "")), "cast_sneak"])
			var warp_c: String = str(parsed_face.get("kw_costs", {}).get("warp", ""))
			if not warp_c.is_empty():
				alt_defs.append(["Warp (Exile at End Step)", warp_c, "cast_warp"])
			var web_c: String = str(parsed_face.get("kw_costs", {}).get("web-slinging", ""))
			if not web_c.is_empty():
				for tap_c in battlefield_non_lands:
					if is_instance_valid(tap_c) and tap_c.is_tapped and get_card_controller_id(tap_c) == local_player_id and MagicRules.is_creature(tap_c.card_data, 0, tap_c):
						alt_defs.append(["Web-slinging (+ Return Tapped Creature)", web_c, "cast_web_slinging"])
						break
			for ad in alt_defs:
				var a_cost: String = ad[1]
				if not a_cost.is_empty() and can_player_potentially_afford(a_cost, local_player_id):
					var sc_txt: String = effect_scope_lower
					if ad[2] == "cast_overload": sc_txt = OracleParser.apply_overload_text(effect_scope_lower).to_lower()
					elif ad[2] == "cast_cleave": sc_txt = OracleParser.apply_cleave_text(effect_scope_lower).to_lower()
					alt_labels.append("%s (%s)" % [ad[0], a_cost])
					alt_entries.append({"cost": a_cost, "meta": ad[2], "scope": sc_txt})
			if alt_labels.size() > 1:
				hud_manager.open_choice_popup("CAST COST — " + face_name, alt_labels, func(a_idx: int):
					var chosen_a: Dictionary = alt_entries[a_idx]
					var m_key := str(chosen_a["meta"])
					if not m_key.is_empty():
						card_node.set_meta(m_key, true)
					if m_key == "cast_sneak":
						var unb := _get_unblocked_attackers(local_player_id)
						if unb.is_empty(): return
						var do_sneak_bounce := func(atk_b: Node3D):
							if not is_instance_valid(atk_b): return
							card_node.set_meta("sneak_def_pid", int(atk_b.get("attacking_target_player_id")))
							zone_manager.move_to_hand(atk_b)
							step_optional_additional_costs.call(str(chosen_a["cost"]), str(chosen_a["scope"]))
						if unb.size() == 1:
							do_sneak_bounce.call(unb[0])
						else:
							var b_opts: Array[String] = []
							for ua in unb: b_opts.append(str(ua.card_data.get("name", "Attacker")))
							hud_manager.open_choice_popup("SNEAK — RETURN UNBLOCKED ATTACKER", b_opts, func(bi: int):
								do_sneak_bounce.call(unb[bi])
							)
					elif m_key == "cast_web_slinging":
						var tapped_cands: Array[Node3D] = []
						for tc in battlefield_non_lands:
							if is_instance_valid(tc) and tc.is_tapped and get_card_controller_id(tc) == local_player_id and MagicRules.is_creature(tc.card_data, 0, tc):
								tapped_cands.append(tc)
						if tapped_cands.is_empty(): return
						if tapped_cands.size() == 1:
							zone_manager.move_to_hand(tapped_cands[0])
							step_optional_additional_costs.call(str(chosen_a["cost"]), str(chosen_a["scope"]))
						else:
							var w_opts: Array[String] = []
							for tc in tapped_cands: w_opts.append(str(tc.card_data.get("name", "Creature")))
							hud_manager.open_choice_popup("WEB-SLINGING — RETURN TAPPED CREATURE", w_opts, func(wi: int):
								zone_manager.move_to_hand(tapped_cands[wi])
								step_optional_additional_costs.call(str(chosen_a["cost"]), str(chosen_a["scope"]))
							)
					else:
						step_optional_additional_costs.call(str(chosen_a["cost"]), str(chosen_a["scope"]))
				)
			else:
				step_optional_additional_costs.call(mana_cost, effect_scope_lower)

		var gift_t_c: String = str(parsed_face.get("gift_type", ""))
		if not gift_t_c.is_empty() and not card_node.has_meta("gift_prompted"):
			card_node.set_meta("gift_prompted", true)
			hud_manager.open_choice_popup("GIFT A %s — %s" % [gift_t_c.to_upper(), face_name], ["Promise Gift (%s)" % gift_t_c, "No Gift"], func(gi: int):
				if gi == 0 and is_instance_valid(card_node): card_node.set_meta("gift_promised", true)
				_cast_card_face(card_node, face_index, is_fuse)
			)
			return
		if card_node.has_meta("gift_prompted"): card_node.remove_meta("gift_prompted")
		var spree_arr: Array = parsed_face.get("spree_modes", [])
		var tiered_arr: Array = parsed_face.get("tiered_modes", [])
		var modes_arr: Array = modal_info.get("modes", [])
		var modal_cnt: int = int(modal_info.get("count", 0))
		if not spree_arr.is_empty():
			var sp_labels: Array[String] = []
			for sm in spree_arr:
				sp_labels.append("+%s — %s" % [str(sm.get("cost", "")), str(sm.get("effect_raw", ""))])
			if spree_arr.size() >= 2:
				sp_labels.append("Choose All Modes")
			hud_manager.open_choice_popup("SPREE — " + face_name, sp_labels, func(si_m: int):
				if si_m < 0 or si_m >= sp_labels.size(): return
				var tot_sp_c := mana_cost
				var eff_sp_m := ""
				if spree_arr.size() >= 2 and si_m == sp_labels.size() - 1:
					var parts_sp: Array[String] = []
					for sm2 in spree_arr:
						tot_sp_c = OracleParser.combine_mana_costs(tot_sp_c, str(sm2.get("cost", "")))
						parts_sp.append(str(sm2.get("effect_raw", "")))
					eff_sp_m = "\n".join(parts_sp)
				else:
					var sm1: Dictionary = spree_arr[si_m]
					tot_sp_c = OracleParser.combine_mana_costs(tot_sp_c, str(sm1.get("cost", "")))
					eff_sp_m = str(sm1.get("effect_raw", ""))
				card_node.set_meta("chosen_modal_text", eff_sp_m)
				step_optional_additional_costs.call(tot_sp_c, eff_sp_m.to_lower())
			)
			return
		elif not tiered_arr.is_empty():
			var tr_labels: Array[String] = []
			for tm_i in tiered_arr:
				tr_labels.append("Tier (+%s) — %s" % [str(tm_i.get("cost", "")), str(tm_i.get("effect_raw", ""))])
			hud_manager.open_choice_popup("TIERED — " + face_name, tr_labels, func(ti_m: int):
				if ti_m < 0 or ti_m >= tiered_arr.size(): return
				var tm_pick: Dictionary = tiered_arr[ti_m]
				var tot_tr_c := OracleParser.combine_mana_costs(mana_cost, str(tm_pick.get("cost", "")))
				var eff_tr_m := str(tm_pick.get("effect_raw", ""))
				card_node.set_meta("chosen_modal_text", eff_tr_m)
				step_optional_additional_costs.call(tot_tr_c, eff_tr_m.to_lower())
			)
			return
		if modal_cnt > 0 and not modes_arr.is_empty():
			var esc_c: String = str(parsed_face.get("escalate_cost", ""))
			var entw_c: String = str(parsed_face.get("entwine_cost", ""))
			if not esc_c.is_empty() and modes_arr.size() >= 2:
				var esc_opts: Array[String] = ["1 Mode (%s)" % mana_cost]
				var esc_costs: Array[String] = [mana_cost]
				var cur_ec := mana_cost
				for m_i in range(2, modes_arr.size() + 1):
					cur_ec = OracleParser.combine_mana_costs(cur_ec, esc_c)
					esc_opts.append("Escalate to %d Modes (%s)" % [m_i, cur_ec])
					esc_costs.append(cur_ec)
				hud_manager.open_choice_popup("ESCALATE — " + face_name, esc_opts, func(es_i: int):
					if es_i < 0 or es_i >= esc_costs.size(): return
					var picked_cnt: int = es_i + 1
					var picked_esc_cost: String = esc_costs[es_i]
					if picked_cnt >= modes_arr.size():
						var all_m_e := "\n".join(modes_arr)
						card_node.set_meta("chosen_modal_text", all_m_e)
						step_optional_additional_costs.call(picked_esc_cost, all_m_e.to_lower())
					else:
						hud_manager.open_modal_choice_popup(face_name, picked_cnt, false, modes_arr, func(chosen_modal_text: String):
							card_node.set_meta("chosen_modal_text", chosen_modal_text)
							step_optional_additional_costs.call(picked_esc_cost, chosen_modal_text.to_lower())
						)
				)
			elif not entw_c.is_empty():
				var entw_tot := OracleParser.combine_mana_costs(mana_cost, entw_c)
				hud_manager.open_choice_popup("ENTWINE — " + face_name, ["Choose %d Mode(s) (%s)" % [modal_cnt, mana_cost], "Entwine All Modes (%s)" % entw_tot], func(e_idx: int):
					if e_idx == 1:
						var all_m := "\n".join(modes_arr)
						card_node.set_meta("chosen_modal_text", all_m)
						step_optional_additional_costs.call(entw_tot, all_m.to_lower())
					else:
						hud_manager.open_modal_choice_popup(face_name, modal_cnt, bool(modal_info.get("allow_repeat", false)), modes_arr, func(chosen_modal_text: String):
							card_node.set_meta("chosen_modal_text", chosen_modal_text)
							step_optional_additional_costs.call(mana_cost, chosen_modal_text.to_lower())
						)
				)
			else:
				hud_manager.open_modal_choice_popup(face_name, modal_cnt, bool(modal_info.get("allow_repeat", false)), modes_arr, func(chosen_modal_text: String):
					card_node.set_meta("chosen_modal_text", chosen_modal_text)
					step_optional_additional_costs.call(mana_cost, chosen_modal_text.to_lower())
				)
		else:
			step_alternative_costs.call(oracle_lower)

# --- MANA PAYMENT & TOKENS ---

func get_max_available_x(mana_cost_str: String, payer_id: int = local_player_id) -> int:
	var x_count := maxi(1, OracleParser.count_x_in_mana_cost(mana_cost_str))
	var non_x_cost := 0
	for result in MANA_COST_REGEX.search_all(mana_cost_str):
		var sym := result.get_string(1).to_upper()
		if sym == "X": continue
		if sym.is_valid_int(): non_x_cost += sym.to_int()
		else: non_x_cost += 1
	var total_avail := 0
	if payer_id == local_player_id:
		for c in mana_pool.keys(): total_avail += int(mana_pool[c])
	for card in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(card) or card.is_tapped: continue
		if get_card_owner_id(card) != payer_id: continue
		var tl := MagicRules.get_card_type_line(card.card_data).to_lower()
		var has_haste: bool = card.has_method("has_keyword") and bool(card.has_keyword("haste"))
		if "creature" in tl and card.has_summoning_sickness and not has_haste: continue
		var o_up := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_upper()
		if "land" in tl or "{T}: ADD" in o_up or "ADD ONE MANA" in o_up:
			total_avail += 1
	return maxi(0, int(float(total_avail - non_x_cost) / float(x_count)))

var _cached_mana_sources_pid: int = -1
var _cached_mana_sources: Array = []

func _collect_untapped_mana_sources(pid: int) -> Array:
	var out: Array = []
	for card in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(card) or not card.is_on_battlefield: continue
		if get_card_controller_id(card) != pid or card.is_tapped: continue
		var tl := MagicRules.get_card_type_line(card.card_data).to_lower()
		var has_haste: bool = card.has_method("has_keyword") and bool(card.has_keyword("haste"))
		if "creature" in tl and card.has_summoning_sickness and not has_haste: continue
		var m_abs := OracleParser.parse_mana_abilities(card.card_data, card)
		if not m_abs.is_empty():
			out.append(m_abs)
	return out

func can_player_potentially_afford(mana_cost_str: String, pid: int = local_player_id, spell_context: Dictionary = {}) -> bool:
	if mana_cost_str.is_empty() or mana_cost_str == "{}" or mana_cost_str == "0":
		return true
	var avail_total := 0
	var avail_colors := {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
	if pid == local_player_id:
		for ck in mana_pool.keys():
			var amt: int = int(mana_pool[ck])
			avail_total += amt
			if avail_colors.has(ck): avail_colors[ck] += amt
		for rm in restricted_mana:
			if not spell_context.is_empty() and not _does_mana_match_context(str(rm.get("restriction", "")), str(rm.get("chosen_type", "")), spell_context):
				continue
			avail_total += 1
			var rc: String = str(rm.get("color", "C"))
			if avail_colors.has(rc): avail_colors[rc] += 1
	var src_lists: Array = _cached_mana_sources if _cached_mana_sources_pid == pid else _collect_untapped_mana_sources(pid)
	for m_abs in src_lists:
		var best_amt := 0
		for ab in m_abs:
			var ab_cost: String = str(ab.get("mana_cost", ""))
			if not ab_cost.is_empty(): continue
			if not spell_context.is_empty() and not _does_mana_match_context(str(ab.get("restriction", "")), str(ab.get("chosen_type", "")), spell_context):
				continue
			best_amt = maxi(best_amt, maxi(1, int(ab.get("amount", 1))))
			for col in ab.get("colors", []):
				var cs := str(col).to_upper()
				if avail_colors.has(cs): avail_colors[cs] += 1
			for fc in ab.get("fixed_combo", []):
				var fcs := str(fc).to_upper()
				if avail_colors.has(fcs): avail_colors[fcs] += 1
		avail_total += best_amt
	var req_total := 0
	var req_colors := {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
	for res in MANA_COST_REGEX.search_all(mana_cost_str):
		var sym := res.get_string(1).to_upper()
		if sym == "X": continue
		elif sym.is_valid_int(): req_total += sym.to_int()
		elif "/" in sym: req_total += 1
		elif req_colors.has(sym):
			req_total += 1
			req_colors[sym] += 1
		else: req_total += 1
	if avail_total < req_total:
		return false
	for rc in req_colors.keys():
		if int(req_colors[rc]) > 0 and int(avail_colors.get(rc, 0)) < int(req_colors[rc]):
			return false
	return true

func _solve_mana_payment(mana_cost_str: String, payer_id: int = local_player_id, spell_context: Dictionary = {}) -> Dictionary:
	if mana_cost_str.is_empty() or mana_cost_str == "{}" or mana_cost_str == "0":
		return {"can_pay": true, "cards_to_tap": [], "tapped_card_colors": {}, "generated_mana_to_add": {}, "used_restricted_indices": [], "life_cost": 0, "e_need": 0, "colored_required": {}, "hybrid_requirements": [], "remaining_generic": 0}
	var e_need: int = mana_cost_str.to_upper().count("{E}")
	if e_need > 0:
		var cur_e: int = int(player_counters.get(payer_id, {}).get("energy", 0))
		if cur_e < e_need: return {"can_pay": false}
		mana_cost_str = mana_cost_str.replace("{E}", "").replace("{e}", "")
		if mana_cost_str.strip_edges().is_empty():
			return {"can_pay": true, "cards_to_tap": [], "tapped_card_colors": {}, "generated_mana_to_add": {}, "used_restricted_indices": [], "life_cost": 0, "e_need": e_need, "colored_required": {}, "hybrid_requirements": [], "remaining_generic": 0}

	var colored_required := {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
	var generic_required := 0
	var hybrid_requirements := []

	for result in MANA_COST_REGEX.search_all(mana_cost_str):
		var symbol := result.get_string(1).to_upper()
		if symbol.is_valid_int():
			generic_required += symbol.to_int()
		elif "/" in symbol:
			var options := []
			var parts := symbol.split("/")
			var is_phy := "P" in parts
			for part in parts:
				part = part.strip_edges()
				if part.is_valid_int(): generic_required += part.to_int()
				elif part in colored_required: options.append(part)
			if is_phy: options.append("P")
			if not options.is_empty(): hybrid_requirements.append(options)
		elif symbol in colored_required:
			colored_required[symbol] += 1

	var active_pool: Dictionary = mana_pool if payer_id == local_player_id else {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
	var temp_pool := active_pool.duplicate()
	var used_restricted_indices: Array[int] = []

	# First try matching restricted mana in pool for colored/colorless requirements
	var missing_colored := colored_required.duplicate()
	if payer_id == local_player_id:
		for ri in range(restricted_mana.size()):
			var rm: Dictionary = restricted_mana[ri]
			if not _does_mana_match_context(str(rm.get("restriction", "")), str(rm.get("chosen_type", "")), spell_context):
				continue
			var rcol: String = str(rm.get("color", "C"))
			if int(missing_colored.get(rcol, 0)) > 0:
				missing_colored[rcol] -= 1
				used_restricted_indices.append(ri)

	for color in missing_colored.keys():
		var available: int = min(int(missing_colored[color]), int(temp_pool[color]))
		missing_colored[color] -= available
		temp_pool[color] -= available

	var missing_hybrid := []
	for options in hybrid_requirements:
		var paid := false
		if payer_id == local_player_id:
			for ri in range(restricted_mana.size()):
				if ri in used_restricted_indices: continue
				var rm: Dictionary = restricted_mana[ri]
				if not _does_mana_match_context(str(rm.get("restriction", "")), str(rm.get("chosen_type", "")), spell_context): continue
				if str(rm.get("color", "")) in options:
					used_restricted_indices.append(ri); paid = true; break
		if not paid:
			for opt in options:
				if opt != "P" and int(temp_pool.get(opt, 0)) > 0:
					temp_pool[opt] -= 1; paid = true; break
		if not paid: missing_hybrid.append(options)

	var remaining_generic := generic_required
	if payer_id == local_player_id:
		for ri in range(restricted_mana.size()):
			if remaining_generic <= 0: break
			if ri in used_restricted_indices: continue
			var rm: Dictionary = restricted_mana[ri]
			if _does_mana_match_context(str(rm.get("restriction", "")), str(rm.get("chosen_type", "")), spell_context):
				used_restricted_indices.append(ri)
				remaining_generic -= 1

	var total_temp_remaining := 0
	for color in temp_pool.keys(): total_temp_remaining += int(temp_pool[color])

	var missing_generic: int = remaining_generic - int(min(remaining_generic, total_temp_remaining))
	var total_missing: int = missing_hybrid.size() + missing_generic
	for color in missing_colored.keys(): total_missing += int(missing_colored[color])

	var cards_to_tap: Array[Node3D] = []
	var tapped_card_colors := {}
	var generated_mana_to_add := {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
	var tap_pool := {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
	var life_cost_state := {"total": 0}

	if total_missing > 0:
		var available_options := []
		var cur_life: int = int(player_life.get(payer_id, 40))
		for card in battlefield_lands + battlefield_non_lands:
			if not is_instance_valid(card) or card.is_tapped: continue
			if spell_context.get("exclude_source", null) == card: continue
			if get_card_controller_id(card) != payer_id: continue
			var type_line := MagicRules.get_card_type_line(card.card_data).to_lower()
			var has_haste: bool = card.has_method("has_keyword") and bool(card.has_keyword("haste"))
			if "creature" in type_line and card.has_summoning_sickness and not has_haste: continue
			for ab in OracleParser.parse_mana_abilities(card.card_data, card):
				if bool(ab.get("sac_cost", false)): continue
				if not str(ab.get("mana_cost", "")).is_empty(): continue
				var l_cost: int = int(ab.get("life_cost", 0))
				if l_cost >= cur_life: continue
				if not _does_mana_match_context(str(ab.get("restriction", "")), str(ab.get("chosen_type", "")), spell_context):
					continue
				var ab_cols_arr: Array = ab.get("colors", [])
				var is_pure_colorless: bool = (ab_cols_arr.size() == 1 and str(ab_cols_arr[0]) == "C")
				var score: int = l_cost * 100 + ab_cols_arr.size() * 12
				if is_pure_colorless: score -= 25
				if not str(ab.get("restriction", "")).is_empty(): score -= 5
				var p_ol_u := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_lower()
				if "sacrifice" in p_ol_u or "draw " in p_ol_u or "equip" in p_ol_u: score += 8
				if "U" in ab_cols_arr: score += 3
				available_options.append({"card": card, "ab": ab, "colors": ab_cols_arr, "score": score})

		available_options.sort_custom(func(a, b): return int(a["score"]) < int(b["score"]))

		var consume_source = func(valid_colors: Array) -> bool:
			for i in range(available_options.size()):
				var opt_d: Dictionary = available_options[i]
				var src_card: Node3D = opt_d["card"]
				if src_card in cards_to_tap: continue
				var ab: Dictionary = opt_d["ab"]
				var ab_cols: Array = opt_d["colors"]
				var chosen_color := ""
				if valid_colors.is_empty(): chosen_color = str(ab_cols[0])
				else:
					for c in valid_colors:
						if c in ab_cols: chosen_color = c; break
				if not chosen_color.is_empty():
					var l_c: int = int(ab.get("life_cost", 0))
					if int(life_cost_state["total"]) + l_c >= cur_life: continue
					life_cost_state["total"] = int(life_cost_state["total"]) + l_c
					cards_to_tap.append(src_card)
					var combo: Array = ab.get("fixed_combo", [])
					var amt: int = int(ab.get("amount", 1))
					if not combo.is_empty():
						tapped_card_colors[src_card] = combo.duplicate()
						for fc in combo:
							generated_mana_to_add[str(fc)] += 1
							tap_pool[str(fc)] += 1
					else:
						tapped_card_colors[src_card] = [chosen_color]
						generated_mana_to_add[chosen_color] += amt
						tap_pool[chosen_color] += amt
					var bonus_tap := get_bonus_mana_for_tap(src_card, tapped_card_colors[src_card], payer_id)
					for bc in bonus_tap:
						tapped_card_colors[src_card].append(bc)
						generated_mana_to_add[bc] = int(generated_mana_to_add.get(bc, 0)) + 1
						tap_pool[bc] = int(tap_pool.get(bc, 0)) + 1
					return true
			return false

		for color in missing_colored.keys():
			while int(missing_colored[color]) > 0:
				if int(tap_pool[color]) > 0:
					tap_pool[color] -= 1
					missing_colored[color] -= 1
				elif consume_source.call([color]):
					tap_pool[color] -= 1
					missing_colored[color] -= 1
				else: return {"can_pay": false}

		for options in missing_hybrid:
			var paid_hyb := false
			var mana_opts := []
			for opt in options:
				if opt != "P": mana_opts.append(opt)
			for opt in mana_opts:
				if int(tap_pool.get(opt, 0)) > 0:
					tap_pool[opt] -= 1; paid_hyb = true; break
			if not paid_hyb and not mana_opts.is_empty():
				if consume_source.call(mana_opts):
					for opt in mana_opts:
						if int(tap_pool.get(opt, 0)) > 0:
							tap_pool[opt] -= 1; paid_hyb = true; break
			if not paid_hyb and ("P" in options):
				if int(player_life.get(payer_id, 0)) - int(life_cost_state["total"]) > 2:
					life_cost_state["total"] = int(life_cost_state["total"]) + 2
					paid_hyb = true
			if not paid_hyb: return {"can_pay": false}

		var any_colors := ["C", "W", "U", "B", "R", "G"]
		while missing_generic > 0:
			for c in any_colors:
				while missing_generic > 0 and int(tap_pool[c]) > 0:
					tap_pool[c] -= 1
					missing_generic -= 1
			if missing_generic <= 0: break
			if not consume_source.call(["C"]) and not consume_source.call(["W", "U", "B", "R", "G"]):
				return {"can_pay": false}

	return {
		"can_pay": true,
		"cards_to_tap": cards_to_tap,
		"tapped_card_colors": tapped_card_colors,
		"generated_mana_to_add": generated_mana_to_add,
		"used_restricted_indices": used_restricted_indices,
		"life_cost": int(life_cost_state["total"]),
		"e_need": e_need,
		"colored_required": colored_required,
		"hybrid_requirements": hybrid_requirements,
		"remaining_generic": remaining_generic
	}

func preview_auto_tap_sources(mana_cost_str: String, payer_id: int = local_player_id, spell_context: Dictionary = {}) -> Array[Node3D]:
	var res := _solve_mana_payment(mana_cost_str, payer_id, spell_context)
	if not bool(res.get("can_pay", false)):
		return []
	var out: Array[Node3D] = []
	for c in res.get("cards_to_tap", []):
		if c is Node3D and is_instance_valid(c):
			out.append(c)
	return out

func can_pay_and_drain_cost(mana_cost_str: String, payer_id: int = local_player_id, spell_context: Dictionary = {}) -> bool:
	var res := _solve_mana_payment(mana_cost_str, payer_id, spell_context)
	if not bool(res.get("can_pay", false)): return false
	last_mana_colors_spent.clear()
	last_phyrexian_life_paid = 0
	last_mana_spent_amount = 0
	var e_need: int = int(res.get("e_need", 0))
	if e_need > 0:
		modify_player_counter(payer_id, "energy", -e_need)
	var active_pool: Dictionary = mana_pool if payer_id == local_player_id else {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
	var used_restricted_indices: Array = res.get("used_restricted_indices", [])
	if payer_id == local_player_id and not used_restricted_indices.is_empty():
		used_restricted_indices.sort()
		used_restricted_indices.reverse()
		for ri in used_restricted_indices:
			if int(ri) >= 0 and int(ri) < restricted_mana.size():
				restricted_mana.remove_at(int(ri))

	var cards_to_tap: Array = res.get("cards_to_tap", [])
	var tapped_card_colors: Dictionary = res.get("tapped_card_colors", {})
	var generated_mana_to_add: Dictionary = res.get("generated_mana_to_add", {})
	for card in cards_to_tap:
		if card is Node3D and is_instance_valid(card):
			card.toggle_tap()
			if tapped_card_colors.has(card): spawn_mana_produced_animation(card, tapped_card_colors[card])
	var life_cost: int = int(res.get("life_cost", 0))
	if life_cost > 0:
		modify_life(payer_id, -life_cost)
	for color in generated_mana_to_add.keys(): active_pool[color] += generated_mana_to_add[color]
	if not cards_to_tap.is_empty(): zone_manager.update_battlefield_positions(true)

	var colored_required: Dictionary = res.get("colored_required", {})
	var hybrid_requirements: Array = res.get("hybrid_requirements", [])
	var remaining_to_pay: int = int(res.get("remaining_generic", 0))
	for color in colored_required:
		var need: int = mini(int(colored_required[color]), int(active_pool[color]))
		active_pool[color] -= need
		if need > 0 and color in ["W", "U", "B", "R", "G"] and not (color in last_mana_colors_spent):
			last_mana_colors_spent.append(color)
	for options in hybrid_requirements:
		var drained_h := false
		for opt in options:
			if opt != "P" and int(active_pool.get(opt, 0)) > 0:
				active_pool[opt] -= 1; drained_h = true
				if opt in ["W", "U", "B", "R", "G"] and not (opt in last_mana_colors_spent):
					last_mana_colors_spent.append(opt)
				break
		if not drained_h and ("P" in options):
			modify_life(payer_id, -2)
			last_phyrexian_life_paid += 2
	for color in ["C", "W", "U", "B", "R", "G"]:
		while remaining_to_pay > 0 and active_pool[color] > 0:
			active_pool[color] -= 1; remaining_to_pay -= 1
			if color in ["W", "U", "B", "R", "G"] and not (color in last_mana_colors_spent):
				last_mana_colors_spent.append(color)

	for col_k_amt in res.get("colored_required", {}).keys():
		last_mana_spent_amount += int(res.get("colored_required", {})[col_k_amt])
	last_mana_spent_amount += (res.get("hybrid_requirements", []) as Array).size() + int(res.get("remaining_generic", 0))
	if payer_id == local_player_id:
		_clear_mana_preview()
		EventBus.notify_mana(mana_pool)
	return true

func spawn_mana_produced_animation(card_node: Variant, colors: Array) -> void:
	var unique_colors := []
	for c in colors:
		if not c in unique_colors: unique_colors.append(c)
	var total := unique_colors.size()
	for i in range(total):
		var c: String = unique_colors[i]
		if not MANA_ICONS.has(c): continue
		var tex: Texture2D = load(MANA_ICONS[c])
		if not tex: continue

		var sprite := Sprite3D.new()
		sprite.texture = tex
		sprite.pixel_size = 0.0006
		sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sprite.transparent = true; sprite.no_depth_test = true
		add_child(sprite)
		if card_node is Node3D and is_instance_valid(card_node): sprite.global_transform = card_node.global_transform
		elif card_node is Vector3: sprite.global_position = card_node
		else: sprite.global_position = central_stack_anchor.global_position
		sprite.position.y += 0.25
		if total > 1: sprite.position.x += (float(i) - float(total - 1) / 2.0) * 0.15

		var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(sprite, "position:y", sprite.position.y + 0.8, 1.2)
		tween.tween_property(sprite, "modulate:a", 0.0, 1.2)
		var spr_id := sprite.get_instance_id()
		tween.chain().tween_callback(func():
			var sr := instance_from_id(spr_id)
			if sr and is_instance_valid(sr): sr.queue_free()
		)

func _spawn_new_token(token_data: Dictionary, count: int = 1, owner_id_override: int = -1) -> void:
	var owner_id: int = owner_id_override if owner_id_override > 0 else turn_manager.active_player_id
	var final_count: int = RulesReplacementAndStatic.apply_token_replacements(count, owner_id, self)
	for _t_i in range(final_count):
		_spawn_single_token_instance(token_data, owner_id)

func _spawn_single_token_instance(token_data: Dictionary, owner_id_override: int = -1) -> Node3D:
	EventBus.play_sfx("token")
	var token: Node3D = _instantiate_card()
	token.card_data = token_data.duplicate(true)
	token.set_meta("owner_id", owner_id_override if owner_id_override > 0 else turn_manager.active_player_id)
	connect_card_signals(token)
	add_child(token)

	token.position = central_stack_anchor.position + Vector3(0, 0.5, 0)
	token.rotation = Vector3.ZERO
	token.is_on_battlefield = true
	if token.has_method("mark_as_token"): token.mark_as_token()
	if token.has_method("setup"): token.setup(token.card_data)
	var start_plus: int = int(token_data.get("starting_plus_counters", 0))
	if start_plus > 0 and token.has_method("modify_counters"):
		var eff_sp := RulesReplacementAndStatic.apply_counter_replacements(token, "+1/+1", start_plus, self)
		if eff_sp > 0: token.modify_counters(eff_sp)
	if bool(token_data.get("etb_tapped", false)):
		token.is_tapped = true
		token.rotation_degrees.y = -90.0
	_apply_etb_tapped_replacement(token, 0)
	if zone_manager and zone_manager.has_method("tag_etb_animation"):
		zone_manager.tag_etb_animation(token, "token")

	var token_id := token.get_instance_id()
	var http := HTTPRequest.new()
	add_child(http)
	var http_id := http.get_instance_id()
	http.request_completed.connect(func(_result, response_code, _headers, body):
		var req_node := instance_from_id(http_id)
		if req_node and is_instance_valid(req_node): req_node.queue_free()
		var token_ref := instance_from_id(token_id) as Node3D
		if token_ref == null or not is_instance_valid(token_ref): return
		if response_code == 200:
			var json := JSON.new()
			if json.parse(body.get_string_from_utf8()) == OK:
				var data: Dictionary = json.get_data()
				if data.get("data") is Array and not data["data"].is_empty():
					var exp_nm := str(token_ref.card_data.get("expected_token_name", "")).to_lower().strip_edges()
					var scry: Dictionary = data["data"][0]
					if not exp_nm.is_empty():
						for cand_s in data["data"]:
							if cand_s is Dictionary and str(cand_s.get("name", "")).to_lower().strip_edges() == exp_nm:
								scry = cand_s
								break
					var face_data: Dictionary = scry["card_faces"][0] if (scry.get("card_faces") is Array and not scry["card_faces"].is_empty()) else scry
					var uris: Dictionary = face_data.get("image_uris", scry.get("image_uris", {}))
					var img_url: String = uris.get("normal", uris.get("small", ""))
					if not img_url.is_empty(): token_ref.card_data["image_url"] = img_url
					if face_data.has("oracle_text") and str(token_ref.card_data.get("oracle_text", "")).is_empty():
						token_ref.card_data["oracle_text"] = str(face_data["oracle_text"])
					if str(token_ref.card_data.get("type_line", "")) == "Token" and face_data.has("type_line"):
						token_ref.card_data["type_line"] = str(face_data["type_line"])
					if face_data.has("power"): token_ref.card_data["power"] = str(face_data["power"])
					if face_data.has("toughness"): token_ref.card_data["toughness"] = str(face_data["toughness"])
					if token_ref.has_method("setup"): token_ref.setup(token_ref.card_data)
					run_state_based_actions()
	)

	if str(token_data.get("image_url", "")).is_empty():
		var raw_q: String = String(token_data.get("query", "")).strip_edges()
		if raw_q.is_empty():
			var t_nm: String = String(token_data.get("name", "Token")).strip_edges()
			raw_q = 't:token "%s"' % t_nm
			var t_pw: String = String(token_data.get("power", "")).strip_edges()
			var t_to: String = String(token_data.get("toughness", "")).strip_edges()
			if not t_pw.is_empty() and not t_to.is_empty():
				raw_q += " pow=%s tou=%s" % [t_pw, t_to]
		var search_url: String = "https://api.scryfall.com/cards/search?q=" + raw_q.uri_encode()
		http.request(search_url, ["User-Agent: MTGBrawlSim/1.0", "Accept: */*"])

	var type_line: String = String(token_data.get("type_line", "")).to_lower()
	if "land" in type_line: battlefield_lands.append(token)
	else: battlefield_non_lands.append(token)
	var start_loy_tok: int = int(token_data.get("starting_loyalty_counters", 0))
	run_state_based_actions()
	if start_loy_tok > 0 and token.has_method("modify_named_counter"):
		token.modify_named_counter("loyalty", start_loy_tok)
	EventBus.notify_etb(token, "TokenSpawner")
	check_and_queue_triggers("ETB", token)
	zone_manager.update_battlefield_positions(true)
	queue_state_based_actions()
	return token

func spawn_token_copy(original_card: Node3D) -> void:
	EventBus.play_sfx("token")
	var token: Node3D = _instantiate_card()
	token.card_data = original_card.card_data.duplicate(true)
	token.set_meta("owner_id", get_card_owner_id(original_card))
	connect_card_signals(token)
	add_child(token)
	if "stored_front_texture" in original_card and original_card.stored_front_texture:
		token.stored_front_texture = original_card.stored_front_texture
	token.global_transform = original_card.global_transform
	if token.has_method("mark_as_token"): token.mark_as_token()
	if token.has_method("setup"): token.setup(token.card_data)
	token.is_on_battlefield = true; token.is_tapped = original_card.is_tapped
	if original_card.has_meta("chosen_x_value"):
		var x_cp: int = int(original_card.get_meta("chosen_x_value"))
		token.set_meta("chosen_x_value", x_cp)
		var cp_ol := str(MagicRules.get_card_attribute(token.card_data, "oracle_text", "")).to_lower()
		if x_cp > 0 and "enters with" in cp_ol and "+1/+1 counter" in cp_ol and token.has_method("modify_counters"):
			token.modify_counters(x_cp * 2 if "twice x" in cp_ol else x_cp)

	var type_line := MagicRules.get_card_type_line(token.card_data).to_lower()
	if "land" in type_line: battlefield_lands.append(token)
	else: battlefield_non_lands.append(token)
	EventBus.notify_etb(token, "Copy")
	check_and_queue_triggers("ETB", token)
	zone_manager.update_battlefield_positions(true)
	queue_state_based_actions()

func is_modal_ui_open() -> bool:
	if hud_manager:
		if hud_manager.search_canvas and is_instance_valid(hud_manager.search_canvas): return true
		if hud_manager.settings_canvas and is_instance_valid(hud_manager.settings_canvas): return true
		if hud_manager.match_log_canvas and is_instance_valid(hud_manager.match_log_canvas): return true
		if hud_manager.controller_help_canvas and is_instance_valid(hud_manager.controller_help_canvas): return true
		if hud_manager.tracker_canvas and is_instance_valid(hud_manager.tracker_canvas): return true
	for n_name in ["DeckSelectorUI", "ScrollablePickerUI", "ActivatedAbilitiesUI", "XStepperUI", "ModalChoiceUI", "ScrySurveilUI", "ManaPopupUI", "GenericChoiceUI", "FaceChoiceUI"]:
		var n := get_node_or_null(n_name)
		if n and is_instance_valid(n): return true
	return false

func _find_visible_scroll_container(root: Node) -> ScrollContainer:
	if root is ScrollContainer and (root as ScrollContainer).is_visible_in_tree():
		return root as ScrollContainer
	for ch in root.get_children():
		var found := _find_visible_scroll_container(ch)
		if found != null: return found
	return null

func _setup_controller_cursor() -> void:
	_controller_cursor_canvas = CanvasLayer.new()
	_controller_cursor_canvas.name = "ControllerCursorHUD"
	_controller_cursor_canvas.layer = 200
	add_child(_controller_cursor_canvas)

	_controller_cursor_node = Control.new()
	_controller_cursor_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controller_cursor_node.visible = false
	_controller_cursor_canvas.add_child(_controller_cursor_node)

	var outer := ColorRect.new()
	outer.color = Color(1.0, 0.85, 0.3, 0.95)
	outer.size = Vector2(18, 18)
	outer.position = Vector2(-9, -9)
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controller_cursor_node.add_child(outer)

	var inner := ColorRect.new()
	inner.color = Color(0.1, 0.12, 0.16, 1.0)
	inner.size = Vector2(10, 10)
	inner.position = Vector2(-5, -5)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controller_cursor_node.add_child(inner)

	var dot := ColorRect.new()
	dot.color = Color(1.0, 1.0, 1.0, 1.0)
	dot.size = Vector2(4, 4)
	dot.position = Vector2(-2, -2)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controller_cursor_node.add_child(dot)

func _get_controller_cursor_pos() -> Vector2:
	if _virtual_cursor_pos.x >= 0.0:
		return _virtual_cursor_pos
	return get_viewport().get_mouse_position()

func _update_controller_cursor(delta: float) -> void:
	if Input.get_connected_joypads().is_empty():
		if _controller_cursor_node: _controller_cursor_node.visible = false
		return
	var vp := get_viewport()
	var vp_size := vp.get_visible_rect().size
	if _virtual_cursor_pos.x < 0.0:
		_virtual_cursor_pos = vp_size * 0.5
	var is_mobile_os := OS.get_name() in ["Android", "iOS"]
	if _controller_cursor_node and is_mobile_os:
		_controller_cursor_node.visible = true
		_controller_cursor_node.position = _virtual_cursor_pos

	var lx: float = Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	var ly: float = Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	if _popup_nav_cooldown > 0.0:
		_popup_nav_cooldown -= delta
	var open_popup := _find_visible_popup_menu(get_tree().root)
	if open_popup != null and open_popup.item_count > 0:
		if absf(ly) > 0.45 and _popup_nav_cooldown <= 0.0:
			var cur_idx: int = open_popup.get_focused_item()
			var step: int = 1 if ly > 0.0 else -1
			var next_idx: int = (cur_idx + step + open_popup.item_count) % open_popup.item_count if cur_idx >= 0 else 0
			open_popup.set_focused_item(next_idx)
			_popup_nav_cooldown = 0.18
		return
	var stick_vec := Vector2(lx, ly)
	if stick_vec.length() > 0.18:
		var prev_pos := _virtual_cursor_pos if is_mobile_os else vp.get_mouse_position()
		var next_pos := (prev_pos + stick_vec * controller_cursor_speed * delta).clamp(Vector2.ZERO, vp_size)
		_virtual_cursor_pos = next_pos
		if _controller_cursor_node and is_mobile_os:
			_controller_cursor_node.position = next_pos
		var screen_pos: Vector2 = vp.get_screen_transform() * next_pos
		var prev_screen_pos: Vector2 = vp.get_screen_transform() * prev_pos
		vp.warp_mouse(screen_pos)
		if is_mobile_os:
			var mot := InputEventMouseMotion.new()
			mot.position = screen_pos
			mot.global_position = screen_pos
			mot.relative = screen_pos - prev_screen_pos
			Input.parse_input_event(mot)

		# Sync 3D card hover when cursor is over the 3D tabletop (not a UI panel)
		if vp.gui_get_hovered_control() == null:
			var hit_obj := _raycast_3d_at_screen_pos(next_pos)
			var hit_card := _find_card_node_from_collider(hit_obj)
			if hit_card != hovered_card:
				if hovered_card != null and is_instance_valid(hovered_card):
					_on_card_unhovered(hovered_card)
				if hit_card != null:
					_on_card_hovered(hit_card)

	if is_modal_ui_open():
		var ry: float = Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
		if absf(ry) > 0.18:
			var sc := _find_visible_scroll_container(self)
			if sc != null:
				sc.scroll_vertical += int(ry * 750.0 * delta)

func _raycast_3d_at_screen_pos(screen_pos: Vector2) -> Object:
	var cam := $Camera3D as Camera3D
	if not cam: return null
	var world := cam.get_world_3d()
	if not world: return null
	var origin := cam.project_ray_origin(screen_pos)
	var target := origin + cam.project_ray_normal(screen_pos) * 120.0
	var query := PhysicsRayQueryParameters3D.create(origin, target)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	var result := world.direct_space_state.intersect_ray(query)
	if result.is_empty(): return null
	return result.get("collider", null)

func _find_card_node_from_collider(obj: Object) -> Node3D:
	var cur: Node = obj as Node
	while cur != null:
		if cur.has_method("get_active_oracle_text"):
			return cur as Node3D
		cur = cur.get_parent()
	return null

func _synthesize_mouse_left_click() -> void:
	var pos: Vector2 = get_viewport().get_screen_transform() * _get_controller_cursor_pos()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	Input.parse_input_event(down)
	call_deferred("_synthesize_mouse_left_release", pos)

func _synthesize_mouse_left_release(pos: Vector2) -> void:
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.button_mask = 0
	up.pressed = false
	up.position = pos
	up.global_position = pos
	Input.parse_input_event(up)

func _find_visible_popup_menu(root: Node) -> PopupMenu:
	for ch in root.get_children():
		if ch is PopupMenu and (ch as PopupMenu).visible:
			return ch as PopupMenu
		var found := _find_visible_popup_menu(ch)
		if found != null:
			return found
	return null

func _activate_ui_control(ctrl: Control) -> bool:
	if ctrl == null or not is_instance_valid(ctrl): return false
	if ctrl is LineEdit:
		var le := ctrl as LineEdit
		if le.editable:
			le.grab_focus()
			le.caret_column = le.text.length()
			if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
				DisplayServer.virtual_keyboard_show(le.text)
			return true
	if ctrl is OptionButton:
		var ob := ctrl as OptionButton
		if not ob.disabled:
			ob.show_popup()
			return true
	if ctrl is CheckBox or ctrl is CheckButton:
		var cb := ctrl as BaseButton
		if not cb.disabled:
			cb.button_pressed = not cb.button_pressed
			cb.emit_signal("toggled", cb.button_pressed)
			cb.emit_signal("pressed")
			return true
	if ctrl is BaseButton:
		var bb := ctrl as BaseButton
		if not bb.disabled:
			bb.emit_signal("pressed")
			return true
	return false

func _handle_joypad_button(btn_idx: int) -> void:
	var vp := get_viewport()
	match btn_idx:
		JOY_BUTTON_BACK:
			hud_manager.toggle_controller_help()
			vp.set_input_as_handled()
		JOY_BUTTON_Y:
			if hud_manager.phase_ui_label:
				turn_manager.request_primary_action()
				vp.set_input_as_handled()
		JOY_BUTTON_START:
			hud_manager.toggle_settings_menu()
			vp.set_input_as_handled()
		JOY_BUTTON_DPAD_UP:
			var open_popup := _find_visible_popup_menu(get_tree().root)
			if open_popup != null and open_popup.item_count > 0:
				var cur_i: int = open_popup.get_focused_item()
				open_popup.set_focused_item((cur_i - 1 + open_popup.item_count) % open_popup.item_count if cur_i >= 0 else 0)
			else:
				var sc := _find_visible_scroll_container(self)
				if sc: sc.scroll_vertical = maxi(0, sc.scroll_vertical - 120)
			vp.set_input_as_handled()
		JOY_BUTTON_DPAD_DOWN:
			var open_popup := _find_visible_popup_menu(get_tree().root)
			if open_popup != null and open_popup.item_count > 0:
				var cur_i: int = open_popup.get_focused_item()
				open_popup.set_focused_item((cur_i + 1) % open_popup.item_count if cur_i >= 0 else 0)
			else:
				var sc := _find_visible_scroll_container(self)
				if sc: sc.scroll_vertical += 120
			vp.set_input_as_handled()
		JOY_BUTTON_B:
			close_top_modal_or_cancel()
			vp.set_input_as_handled()
		JOY_BUTTON_DPAD_LEFT:
			if _controller_held_hand_card != null and is_instance_valid(_controller_held_hand_card) and (_controller_held_hand_card in hand_cards):
				_controller_hand_reordered = true
				_reorder_hand_card(_controller_held_hand_card, -1)
				vp.set_input_as_handled()
				return
		JOY_BUTTON_DPAD_RIGHT:
			if _controller_held_hand_card != null and is_instance_valid(_controller_held_hand_card) and (_controller_held_hand_card in hand_cards):
				_controller_hand_reordered = true
				_reorder_hand_card(_controller_held_hand_card, 1)
				vp.set_input_as_handled()
				return
		JOY_BUTTON_A:
			var open_popup := _find_visible_popup_menu(get_tree().root)
			if open_popup != null:
				var p_idx: int = open_popup.get_focused_item()
				if p_idx < 0 and open_popup.item_count > 0:
					var mp: Vector2 = open_popup.get_mouse_position()
					var row_h: float = maxf(1.0, float(open_popup.size.y) / float(open_popup.item_count))
					p_idx = clampi(int(mp.y / row_h), 0, open_popup.item_count - 1)
				if p_idx >= 0 and p_idx < open_popup.item_count:
					var item_id: int = open_popup.get_item_id(p_idx)
					open_popup.index_pressed.emit(p_idx)
					open_popup.id_pressed.emit(item_id)
					open_popup.hide()
				vp.set_input_as_handled()
				return
			var hovered_ctrl := vp.gui_get_hovered_control()
			if _activate_ui_control(hovered_ctrl):
				vp.set_input_as_handled()
				return
			if hovered_ctrl != null:
				_synthesize_mouse_left_click()
				vp.set_input_as_handled()
				return
			var hit_obj := _raycast_3d_at_screen_pos(_get_controller_cursor_pos())
			var target_card := hovered_card if (hovered_card != null and is_instance_valid(hovered_card)) else _find_card_node_from_collider(hit_obj)
			if target_card != null and is_instance_valid(target_card):
				if target_card.is_on_battlefield:
					_on_card_clicked_on_battlefield(target_card, MOUSE_BUTTON_LEFT)
				elif target_card in hand_cards:
					_controller_held_hand_card = target_card
					_controller_hand_reordered = false
				else:
					_on_card_played(target_card)
			elif hit_obj is Node and (hit_obj as Node).has_meta("zone_kind"):
				var zn := hit_obj as Node
				var pid: int = int(zn.get_meta("zone_pid"))
				var zkind: String = str(zn.get_meta("zone_kind"))
				if zkind == "graveyard":
					var cards: Array = graveyard_stack if pid == local_player_id else player_graveyards.get(pid, [])
					hud_manager.open_zone_viewer("%s's Graveyard" % get_player_display_name(pid), cards, pid)
				else:
					var cards: Array = exile_stack if pid == local_player_id else player_exile.get(pid, [])
					hud_manager.open_zone_viewer("%s's Exile" % get_player_display_name(pid), cards, pid)
			else:
				_synthesize_mouse_left_click()
			vp.set_input_as_handled()
		JOY_BUTTON_X:
			var target_card := hovered_card if (hovered_card != null and is_instance_valid(hovered_card)) else _find_card_node_from_collider(_raycast_3d_at_screen_pos(_get_controller_cursor_pos()))
			if target_card != null and is_instance_valid(target_card) and target_card.is_on_battlefield:
				if turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS and turn_manager.is_local_player_turn() and get_card_owner_id(target_card) == local_player_id:
					combat_manager.handle_declare_attacker_key(target_card, false)
				else:
					hud_manager.open_activated_abilities_menu(target_card)
				vp.set_input_as_handled()
		JOY_BUTTON_LEFT_SHOULDER:
			if turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS and turn_manager.is_local_player_turn():
				var target_card := hovered_card if (hovered_card != null and is_instance_valid(hovered_card)) else _find_card_node_from_collider(_raycast_3d_at_screen_pos(_get_controller_cursor_pos()))
				if target_card != null and is_instance_valid(target_card) and target_card.is_on_battlefield and get_card_owner_id(target_card) == local_player_id:
					combat_manager.handle_declare_attacker_key(target_card, true)
				else:
					for c in battlefield_non_lands:
						if is_instance_valid(c) and bool(c.get("is_attacking")) and get_card_owner_id(c) == local_player_id:
							combat_manager.handle_declare_attacker_key(c, true)
			elif hud_manager.search_canvas and hud_manager.search_canvas.is_inside_tree():
				hud_manager.search_canvas.queue_free(); hud_manager.search_canvas = null
			else:
				hud_manager.open_zone_viewer("%s's Graveyard" % get_player_display_name(local_player_id), graveyard_stack, local_player_id)
			vp.set_input_as_handled()
		JOY_BUTTON_RIGHT_SHOULDER:
			if turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS and turn_manager.is_local_player_turn():
				combat_manager.cycle_next_attacker()
			elif hud_manager.search_canvas and hud_manager.search_canvas.is_inside_tree():
				hud_manager.search_canvas.queue_free(); hud_manager.search_canvas = null
			else:
				hud_manager.open_zone_viewer("%s's Exile" % get_player_display_name(local_player_id), exile_stack, local_player_id)
			vp.set_input_as_handled()
		JOY_BUTTON_LEFT_STICK:
			if turn_manager.is_local_player_turn():
				if hovered_card and hovered_card.is_on_battlefield:
					zone_manager.untap_single_card(hovered_card)
				else:
					zone_manager.untap_all(local_player_id)
				vp.set_input_as_handled()


func close_top_modal_or_cancel() -> void:
	var focus_ctrl := get_viewport().gui_get_focus_owner()
	if focus_ctrl is LineEdit:
		focus_ctrl.release_focus()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_hide()
		return
	var open_popup := _find_visible_popup_menu(get_tree().root)
	if open_popup != null:
		open_popup.hide()
		return
	if hud_manager.settings_canvas and is_instance_valid(hud_manager.settings_canvas):
		hud_manager.toggle_settings_menu()
		return
	if hud_manager.tracker_canvas and is_instance_valid(hud_manager.tracker_canvas):
		hud_manager.toggle_table_trackers()
		return
	if hud_manager.match_log_canvas and is_instance_valid(hud_manager.match_log_canvas):
		hud_manager.toggle_match_log()
		return
	if hud_manager.controller_help_canvas and is_instance_valid(hud_manager.controller_help_canvas):
		hud_manager.toggle_controller_help()
		return
	var dismissibles := get_tree().get_nodes_in_group("dismissible_popup")
	if not dismissibles.is_empty():
		var top_p: Node = dismissibles[dismissibles.size() - 1]
		if is_instance_valid(top_p):
			top_p.queue_free()
			return
	var act_popup := get_node_or_null("ActivatedAbilitiesUI")
	if act_popup:
		act_popup.queue_free()
		return
	if hud_manager.search_canvas and hud_manager.search_canvas.is_inside_tree():
		hud_manager.search_canvas.queue_free(); hud_manager.search_canvas = null
		return
	if hud_manager.targeting_attachment != null or hud_manager.active_target_callback.is_valid():
		hud_manager.cancel_attachment_targeting()
		return
	if combat_manager.selected_blocker != null:
		if is_instance_valid(combat_manager.selected_blocker) and combat_manager.selected_blocker.has_method("set_highlight"):
			combat_manager.selected_blocker.set_highlight(false)
		combat_manager.selected_blocker = null


func is_network_multiplayer() -> bool:
	return network_manager != null and network_manager.is_network_active()

func is_human_seat(pid: int) -> bool:
	if is_network_multiplayer():
		return network_manager.is_seat_human(pid)
	return pid == local_player_id

func _decode_image_buffer(bytes: PackedByteArray) -> Image:
	if bytes.is_empty(): return null
	var img := Image.new()
	if img.load_webp_from_buffer(bytes) == OK: return img
	if img.load_jpg_from_buffer(bytes) == OK: return img
	if img.load_png_from_buffer(bytes) == OK: return img
	return null

func set_player_sleeve_bytes(pid: int, raw_bytes: PackedByteArray) -> void:
	var img := _decode_image_buffer(raw_bytes)
	if img != null:
		player_sleeve_textures[pid] = ImageTexture.create_from_image(img)

func set_player_playmat_bytes(pid: int, raw_bytes: PackedByteArray) -> void:
	var img := _decode_image_buffer(raw_bytes)
	if img != null:
		var tex := ImageTexture.create_from_image(img)
		if player_playmat_meshes.has(pid) and is_instance_valid(player_playmat_meshes[pid]):
			var mi: MeshInstance3D = player_playmat_meshes[pid]
			var top_art: MeshInstance3D = mi.get_node_or_null("TopArt")
			var target_mi: MeshInstance3D = top_art if top_art != null else mi
			target_mi.set_surface_override_material(0, _create_playmat_art_material(tex))

func play_room_entry_transition(from_canvas: CanvasLayer = null) -> void:
	var cam := get_node_or_null("Camera3D") as CameraControls
	if cam != null:
		var end_pos: Vector3 = cam.home_position
		var start_pos: Vector3 = end_pos + Vector3(0.0, 2.4, 3.6).rotated(Vector3.UP, cam.home_rotation.y)
		cam.position = start_pos
		var cam_tw := create_tween()
		cam_tw.tween_property(cam, "position", end_pos, 1.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var vp_sz := get_viewport().get_visible_rect().size
	if from_canvas != null and is_instance_valid(from_canvas):
		from_canvas.layer = 195
		var c_tw := from_canvas.create_tween().set_parallel(true)
		for ch in from_canvas.get_children():
			if ch is Control:
				var ctrl := ch as Control
				ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				ctrl.pivot_offset = vp_sz * 0.5
				c_tw.tween_property(ctrl, "scale", Vector2(1.26, 1.26), 1.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
				c_tw.tween_property(ctrl, "modulate:a", 0.0, 1.20).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		c_tw.chain().tween_callback(func():
			if is_instance_valid(from_canvas): from_canvas.queue_free()
		)
	else:
		var veil := CanvasLayer.new()
		veil.name = "RoomEntryVeil"
		veil.layer = 195
		add_child(veil)
		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color(0.145, 0.30, 0.58, 1.0), Color(0.085, 0.145, 0.27, 1.0), Color(0.055, 0.085, 0.155, 1.0)])
		grad.offsets = PackedFloat32Array([0.0, 0.52, 1.0])
		var g_tex := GradientTexture2D.new()
		g_tex.gradient = grad
		g_tex.fill = GradientTexture2D.FILL_RADIAL
		g_tex.fill_from = Vector2(0.5, 0.54)
		g_tex.fill_to = Vector2(0.5, 1.25)
		g_tex.width = 512; g_tex.height = 512
		var bg := TextureRect.new()
		bg.texture = g_tex
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.pivot_offset = vp_sz * 0.5
		veil.add_child(bg)
		var v_tw := veil.create_tween().set_parallel(true)
		v_tw.tween_property(bg, "scale", Vector2(1.26, 1.26), 1.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		v_tw.tween_property(bg, "modulate:a", 0.0, 1.25).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		v_tw.chain().tween_callback(func():
			if is_instance_valid(veil): veil.queue_free()
		)

func move_local_camera_to_seat(pid: int) -> void:
	var cam := get_node_or_null("Camera3D") as CameraControls
	if not player_stations.has(pid) or not cam: return
	var st: Dictionary = player_stations[pid]
	var cfg: Dictionary = st.get("config", {})
	var st_node: Node3D = st.get("station", null)
	if not st_node: return
	var ry: float = float(cfg.get("rotation_y", 0.0))
	var gy_v: Vector3 = cfg.get("gy", Vector3(-3.85, 0.01, -0.3))
	var cam_local := Vector3(0.0, 3.35, gy_v.z + 2.2)
	var cam_world: Vector3 = st_node.global_position + cam_local.rotated(Vector3.UP, ry)
	if pid == 1:
		cam_world = Vector3(0.0, 3.35, 7.65)
	var pitch_rad: float = deg_to_rad(cam.home_pitch_degrees)
	cam.home_position = cam_world
	cam.home_rotation = Vector3(pitch_rad, ry, 0.0)
	cam.position = cam_world
	cam.rotation = cam.home_rotation
	cam.target_y = cam_world.y
	library_anchor = st["library"]
	graveyard_anchor = st["graveyard"]
	command_zone_anchor = st["command_zone"]
	exile_anchor = st["exile"]

func _on_network_match_start(_seed_val: int, starting_pid: int, seat_decks: Dictionary) -> void:
	starting_player_id = starting_pid
	local_player_id = network_manager.get_local_seat_id()
	move_local_camera_to_seat(local_player_id)
	var ds := get_node_or_null("DeckSelectorUI")
	if ds and is_instance_valid(ds): ds.queue_free()
	if hud_manager and hud_manager.lobby_canvas and is_instance_valid(hud_manager.lobby_canvas):
		hud_manager.lobby_canvas.queue_free()
		hud_manager.lobby_canvas = null
	for s_id in network_manager.seat_cosmetics.keys():
		var cos_d: Dictionary = network_manager.seat_cosmetics[s_id]
		set_player_sleeve_bytes(int(s_id), cos_d.get("sleeve_bytes", PackedByteArray()))
		set_player_playmat_bytes(int(s_id), cos_d.get("playmat_bytes", PackedByteArray()))
	if deck_loader and deck_loader.has_method("load_and_spawn_network_decks"):
		deck_loader.load_and_spawn_network_decks(seat_decks)

var _net_sync_queued: bool = false
var _last_resync_req_msec: int = 0
var _net_state_seq: int = 0
var _expected_net_seq: int = 0

func find_card_by_net_uid(uid: int) -> Node3D:
	if uid <= 0: return null
	var pools: Array = [battlefield_lands, battlefield_non_lands, hand_cards, graveyard_stack, exile_stack, library_stack, command_zone_cards, active_stack]
	for pid in [1, 2, 3, 4]:
		pools.append(player_hands.get(pid, []))
		pools.append(player_graveyards.get(pid, []))
		pools.append(player_exile.get(pid, []))
		pools.append(player_libraries.get(pid, []))
		pools.append(player_command_zones.get(pid, []))
	for pool in pools:
		for item in pool:
			if item is Node3D and is_instance_valid(item) and "net_uid" in item and int(item.net_uid) == uid:
				return item as Node3D
			if item is Node3D and is_instance_valid(item) and "attachments" in item:
				for att in item.attachments:
					if is_instance_valid(att) and "net_uid" in att and int(att.net_uid) == uid:
						return att as Node3D
	return null

func dispatch_card_tap_delta(card_node: Node3D) -> void:
	if not is_network_multiplayer() or not is_instance_valid(card_node) or not ("net_uid" in card_node): return
	network_manager.dispatch_game_action("DELTA_CARD_TAP", {"uid": int(card_node.net_uid), "tapped": bool(card_node.is_tapped)})

func dispatch_card_counters_delta(card_node: Node3D) -> void:
	if not is_network_multiplayer() or not is_instance_valid(card_node) or not ("net_uid" in card_node): return
	network_manager.dispatch_game_action("DELTA_CARD_COUNTERS", {
		"uid": int(card_node.net_uid),
		"plus": int(card_node.counter_amount) if "counter_amount" in card_node else 0,
		"custom": card_node.custom_counters.duplicate() if "custom_counters" in card_node else {}
	})

func _request_resync_throttled() -> void:
	if not is_network_multiplayer() or (network_manager != null and network_manager.is_hosting): return
	var now := Time.get_ticks_msec()
	if now - _last_resync_req_msec < 1200: return
	_last_resync_req_msec = now
	network_manager.dispatch_game_action("REQUEST_RESYNC", {})

func sync_network_state() -> void:
	if not is_network_multiplayer() or _net_sync_queued:
		return
	_net_sync_queued = true
	call_deferred("_do_sync_network_state")

func _do_sync_network_state() -> void:
	_net_sync_queued = false
	if not is_network_multiplayer(): return
	_net_state_seq += 1
	var snap := GameSerializer.serialize_state(self)
	snap["state_seq"] = _net_state_seq
	snap["checksum"] = NetworkManager.compute_state_checksum(self)
	network_manager.dispatch_game_action("STATE_RESYNC", snap)

func _on_network_action_received(sender_seat: int, action_type: String, payload: Dictionary) -> void:
	match action_type:
		"PASS_PRIORITY":
			var passed_pid: int = int(payload.get("passed_pid", sender_seat))
			if sender_seat != 1 and passed_pid != sender_seat:
				return
			var p_turn: int = int(payload.get("turn", turn_manager.turn_number))
			var p_phase: int = int(payload.get("phase", int(turn_manager.current_turn_phase)))
			var remote_cs: int = int(payload.get("checksum", -1))
			if remote_cs != -1 and remote_cs != NetworkManager.compute_state_checksum(self):
				_request_resync_throttled()
			if turn_manager.priority_player_id == passed_pid and p_turn == turn_manager.turn_number and p_phase == int(turn_manager.current_turn_phase):
				turn_manager.pass_priority(true)
			elif p_turn > turn_manager.turn_number or (p_turn == turn_manager.turn_number and p_phase != int(turn_manager.current_turn_phase)) or turn_manager.priority_player_id != passed_pid:
				_request_resync_throttled()
		"SET_YIELD_STATE":
			var y_pid: int = int(payload.get("pid", sender_seat))
			if sender_seat == 1 or y_pid == sender_seat:
				network_manager.seat_yielding[y_pid] = bool(payload.get("yielding", false))
				if hud_manager and hud_manager.has_method("update_phase_ui"):
					hud_manager.update_phase_ui()
		"MODIFY_LIFE":
			modify_life(int(payload.get("pid", sender_seat)), int(payload.get("delta", 0)), true)
		"SET_MONARCH":
			set_monarch(int(payload.get("pid", sender_seat)), true)
		"SET_INITIATIVE":
			set_initiative(int(payload.get("pid", sender_seat)), true)
		"SET_DAY_NIGHT":
			set_day_night(str(payload.get("state", "")), true)
		"QUICK_EMOTE":
			var q_msg := str(payload.get("msg", "")).strip_edges()
			if not q_msg.is_empty() and hud_manager and hud_manager.has_method("show_toast"):
				hud_manager.show_toast("%s: %s" % [get_player_display_name(sender_seat), q_msg], Color(0.55, 0.88, 1.0, 1.0))
		"SET_FIRST_PLAYER":
			if hud_manager and hud_manager.has_method("hide_dice_roll_banner"):
				hud_manager.hide_dice_roll_banner()
			var chosen_pid: int = int(payload.get("pid", 1))
			starting_player_id = chosen_pid
			if hud_manager:
				hud_manager.show_toast("P%d (%s) goes first!" % [chosen_pid, get_player_display_name(chosen_pid)], Color(0.95, 0.78, 0.35, 1.0))
			start_mulligan_phase()
		"ROLL_FIRST_PLAYER_D20":
			var rounds_arr: Array = payload.get("rounds", [])
			var win_pid: int = int(payload.get("winner", 1))
			_play_d20_roll_sequence(rounds_arr, win_pid)
		"DICE_ADVANCE":
			_dice_advance_signal.emit()
		"REQUEST_RESYNC":
			if (network_manager != null and network_manager.is_hosting):
				sync_network_state()
		"MULLIGAN_READY":
			var m_pid := int(payload.get("pid", sender_seat))
			_net_mulligan_ready[m_pid] = true
			if (network_manager != null and network_manager.is_hosting) and payload.has("hand_names") and m_pid != local_player_id:
				var wanted_hand: Array = payload["hand_names"]
				var pool: Array = player_hands.get(m_pid, []) + player_libraries.get(m_pid, [])
				var new_h: Array = []
				for wn in wanted_hand:
					for c_p in pool:
						if is_instance_valid(c_p) and str(c_p.card_data.get("name", "")) == str(wn) and not (c_p in new_h):
							new_h.append(c_p); break
				var new_l: Array = []
				for c_p in pool:
					if is_instance_valid(c_p) and not (c_p in new_h): new_l.append(c_p)
				player_hands[m_pid] = new_h
				player_libraries[m_pid] = new_l
				zone_manager.update_opponent_hand_positions(m_pid, false)
			_check_all_mulligans_ready()
		"ALL_MULLIGANS_DONE":
			starting_player_id = int(payload.get("starting_pid", starting_player_id))
			_begin_turn_one_after_mulligans()
		"DELTA_CARD_TAP":
			var c_tap := find_card_by_net_uid(int(payload.get("uid", 0)))
			if c_tap != null:
				var want_tap := bool(payload.get("tapped", false))
				if c_tap.is_tapped != want_tap:
					c_tap.is_tapped = want_tap
					c_tap.rotation.y = deg_to_rad(-90.0) if want_tap else 0.0
		"DELTA_CARD_COUNTERS":
			var c_cnt := find_card_by_net_uid(int(payload.get("uid", 0)))
			if c_cnt != null:
				if "counter_amount" in c_cnt: c_cnt.counter_amount = int(payload.get("plus", 0))
				if "custom_counters" in c_cnt and payload.get("custom") is Dictionary: c_cnt.custom_counters = (payload["custom"] as Dictionary).duplicate()
				if c_cnt.has_method("refresh_visual_status"): c_cnt.refresh_visual_status()
		"PING_SEAT":
			var tgt_p := int(payload.get("target_pid", 0))
			if tgt_p == local_player_id and hud_manager and hud_manager.has_method("show_toast"):
				EventBus.play_sfx("priority")
				hud_manager.show_toast("🔔 %s nudged you — your priority!" % get_player_display_name(sender_seat), Color(1.0, 0.84, 0.28, 1.0))
		"QUICK_EMOTE":
			var e_pid := int(payload.get("pid", sender_seat))
			var e_msg := str(payload.get("msg", ""))
			if not e_msg.is_empty():
				spawn_floating_3d_text(e_pid, e_msg, Color(0.65, 0.90, 1.0, 1.0))
				if hud_manager and hud_manager.has_method("show_toast"):
					hud_manager.show_toast("%s: %s" % [get_player_display_name(e_pid), e_msg], Color(0.65, 0.90, 1.0, 1.0))
		"STATE_RESYNC":
			var incoming_seq := int(payload.get("state_seq", 0))
			if incoming_seq > 0 and incoming_seq < _expected_net_seq:
				return
			if incoming_seq > 0:
				_expected_net_seq = incoming_seq
			GameSerializer.restore_state(self, payload)
			if turn_manager:
				turn_manager._mark_priority_changed()
			call_deferred("resume_gameplay_after_decision")
			if hud_manager and hud_manager.has_method("update_phase_ui"):
				hud_manager.update_phase_ui()


func has_split_second_on_stack() -> bool:
	for item in active_stack:
		if item is Node3D and is_instance_valid(item) and "parsed_abilities" in item:
			if bool(item.parsed_abilities.get("has_split_second", false)):
				return true
	return false

func on_spell_cast_mechanics(card_node: Node3D) -> void:
	if is_instance_valid(card_node):
		var c_owner := get_card_owner_id(card_node)
		var c_tl := MagicRules.get_card_type_line(card_node.card_data).to_lower()
		if not ("creature" in c_tl):
			for p in battlefield_non_lands:
				if is_instance_valid(p) and get_card_controller_id(p) == c_owner and p.has_method("has_keyword") and bool(p.has_keyword("prowess")):
					p.temp_power_modifier += 1; p.temp_toughness_modifier += 1; p.refresh_visual_status()
		var spent_inc: int = int(card_node.get_meta("mana_spent_to_cast")) if card_node.has_meta("mana_spent_to_cast") else int(round(float(card_node.card_data.get("cmc", 0.0))))
		for p_inc in battlefield_non_lands:
			if is_instance_valid(p_inc) and p_inc.is_on_battlefield and get_card_controller_id(p_inc) == c_owner and MagicRules.is_creature(p_inc.card_data, 0, p_inc) and p_inc.has_method("has_keyword") and bool(p_inc.has_keyword("increment")):
				if spent_inc > int(p_inc.dynamic_power) or spent_inc > int(p_inc.dynamic_toughness):
					if p_inc.has_method("modify_counters"): p_inc.modify_counters(1)
		for ep in battlefield_non_lands + battlefield_lands:
			if is_instance_valid(ep) and get_card_controller_id(ep) == c_owner and ep.has_method("has_keyword") and bool(ep.has_keyword("extort")):
				if c_owner == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup") and can_player_potentially_afford("{W/B}", c_owner):
					hud_manager.open_choice_popup("EXTORT — Pay {W/B}?", ["Pay {W/B} (Each opponent loses 1, you gain)", "Decline"], func(ex_i: int):
						if ex_i == 0 and can_pay_and_drain_cost("{W/B}", c_owner):
							var gained := 0
							for op in [1, 2, 3, 4]:
								if op != c_owner and not is_player_eliminated(op):
									modify_life(op, -1); gained += 1
							if gained > 0: modify_life(c_owner, gained)
					)
				elif c_owner != local_player_id and can_pay_and_drain_cost("{W/B}", c_owner):
					var gained_ai := 0
					for op in [1, 2, 3, 4]:
						if op != c_owner and not is_player_eliminated(op):
							modify_life(op, -1); gained_ai += 1
					if gained_ai > 0: modify_life(c_owner, gained_ai)
		if card_node.has_method("has_keyword") and bool(card_node.has_keyword("ascend")):
			var perm_cnt := 0
			for pm in battlefield_lands + battlefield_non_lands:
				if is_instance_valid(pm) and get_card_controller_id(pm) == c_owner: perm_cnt += 1
			if perm_cnt >= 10:
				if not player_statuses.has(c_owner): player_statuses[c_owner] = []
				if not ("City's Blessing" in player_statuses[c_owner]):
					player_statuses[c_owner].append("City's Blessing")
					refresh_command_info_stations()
	spells_cast_this_turn += 1
	if not is_instance_valid(card_node) or not ("parsed_abilities" in card_node): return
	var pa: Dictionary = card_node.parsed_abilities
	var owner_id: int = get_card_owner_id(card_node)
	if bool(pa.get("has_storm", false)) and spells_cast_this_turn > 1:
		var face_idx: int = int(card_node.get("active_face_index")) if "active_face_index" in card_node else 0
		var eff := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_idx))
		var tgt_ref: Variant = card_node.get_meta("chosen_target") if card_node.has_meta("chosen_target") else null
		var t_req: String = str(card_node.get_meta("target_requirement")) if card_node.has_meta("target_requirement") else ""
		for _s in range(spells_cast_this_turn - 1):
			_finalize_push_ability_to_stack(card_node, {"effect_raw": eff, "target_requirement": t_req}, "Storm Copy", tgt_ref)
	var rep_cnt: int = int(card_node.get_meta("replicate_count")) if card_node.has_meta("replicate_count") else 0
	if rep_cnt > 0:
		card_node.remove_meta("replicate_count")
		var face_idx_r: int = int(card_node.get("active_face_index")) if "active_face_index" in card_node else 0
		var eff_r := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_idx_r))
		var tgt_r: Variant = card_node.get_meta("chosen_target") if card_node.has_meta("chosen_target") else null
		var t_req_r: String = str(card_node.get_meta("target_requirement")) if card_node.has_meta("target_requirement") else ""
		for _r in range(rep_cnt):
			_finalize_push_ability_to_stack(card_node, {"effect_raw": eff_r, "target_requirement": t_req_r}, "Replicate Copy", tgt_r)
	if card_node.has_method("has_keyword") and bool(card_node.has_keyword("conspire")) and not bool(card_node.get_meta("is_conspire_copy", false)):
		var sp_cols: Array = card_node.card_data.get("colors", [])
		var con_cands: Array[Node3D] = []
		for cc_n in battlefield_non_lands:
			if not is_instance_valid(cc_n) or not cc_n.is_on_battlefield or get_card_controller_id(cc_n) != owner_id or cc_n.is_tapped: continue
			if not MagicRules.is_creature(cc_n.card_data, 0, cc_n): continue
			var c_cols: Array = cc_n.card_data.get("colors", [])
			var shares_c := false
			for sc in sp_cols:
				if sc in c_cols: shares_c = true; break
			if shares_c: con_cands.append(cc_n)
		if con_cands.size() >= 2:
			var face_idx_cn: int = int(card_node.get("active_face_index")) if "active_face_index" in card_node else 0
			var eff_cn := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_idx_cn))
			var tgt_cn: Variant = card_node.get_meta("chosen_target") if card_node.has_meta("chosen_target") else null
			var t_req_cn: String = str(card_node.get_meta("target_requirement")) if card_node.has_meta("target_requirement") else ""
			if owner_id == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
				hud_manager.open_choice_popup("CONSPIRE — TAP 2 CREATURES TO COPY?", ["Tap %s & %s" % [str(con_cands[0].card_data.get("name", "Creature")), str(con_cands[1].card_data.get("name", "Creature"))], "Decline"], func(ci2: int):
					if ci2 == 0 and is_instance_valid(con_cands[0]) and is_instance_valid(con_cands[1]):
						con_cands[0].toggle_tap(); con_cands[1].toggle_tap()
						zone_manager.update_battlefield_positions(true)
						_finalize_push_ability_to_stack(card_node, {"effect_raw": eff_cn, "target_requirement": t_req_cn}, "Conspire Copy", tgt_cn)
				)
			elif owner_id != local_player_id:
				con_cands[0].toggle_tap(); con_cands[1].toggle_tap()
				zone_manager.update_battlefield_positions(true)
				_finalize_push_ability_to_stack(card_node, {"effect_raw": eff_cn, "target_requirement": t_req_cn}, "Conspire Copy", tgt_cn)
	if card_node.has_meta("casualty_copied") and bool(card_node.get_meta("casualty_copied")):
		card_node.remove_meta("casualty_copied")
		var face_idx_c: int = int(card_node.get("active_face_index")) if "active_face_index" in card_node else 0
		var eff_c := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_idx_c))
		var tgt_c: Variant = card_node.get_meta("chosen_target") if card_node.has_meta("chosen_target") else null
		var t_req_c: String = str(card_node.get_meta("target_requirement")) if card_node.has_meta("target_requirement") else ""
		_finalize_push_ability_to_stack(card_node, {"effect_raw": eff_c, "target_requirement": t_req_c}, "Casualty Copy", tgt_c)
	var d_list: Array = delayed_spell_copy_triggers.get(owner_id, [])
	if not d_list.is_empty():
		var face_idx_d: int = int(card_node.get("active_face_index")) if "active_face_index" in card_node else 0
		var mc_d := str(MagicRules.get_card_attribute(card_node.card_data, "mana_cost", "", face_idx_d)).to_upper()
		var tl_d := MagicRules.get_card_type_line(card_node.card_data, face_idx_d).to_lower()
		var has_x_d: bool = ("{X}" in mc_d) or card_node.has_meta("chosen_x_value")
		var is_is_d: bool = ("instant" in tl_d or "sorcery" in tl_d)
		var remaining_d: Array = []
		for trig_d in d_list:
			var match_x: bool = (not bool(trig_d.get("require_x", false))) or has_x_d
			var match_is: bool = (not bool(trig_d.get("require_instant_sorcery", false))) or is_is_d
			if match_x and match_is:
				if is_is_d:
					var eff_d := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_idx_d))
					var tgt_d: Variant = card_node.get_meta("chosen_target") if card_node.has_meta("chosen_target") else null
					var t_req_d: String = str(card_node.get_meta("target_requirement")) if card_node.has_meta("target_requirement") else ""
					_finalize_push_ability_to_stack(card_node, {"effect_raw": eff_d, "target_requirement": t_req_d}, "Spell Copy (%s)" % str(trig_d.get("source", "Copy")), tgt_d)
				else:
					spawn_token_copy(card_node)
			else:
				remaining_d.append(trig_d)
		delayed_spell_copy_triggers[owner_id] = remaining_d
	if card_node.has_method("has_keyword") and bool(card_node.has_keyword("gravestorm")) and permanents_put_into_graveyard_this_turn > 0:
		var face_idx_g: int = int(card_node.get("active_face_index")) if "active_face_index" in card_node else 0
		var eff_g := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_idx_g))
		var tgt_g: Variant = card_node.get_meta("chosen_target") if card_node.has_meta("chosen_target") else null
		var t_req_g: String = str(card_node.get_meta("target_requirement")) if card_node.has_meta("target_requirement") else ""
		for _g in range(permanents_put_into_graveyard_this_turn):
			_finalize_push_ability_to_stack(card_node, {"effect_raw": eff_g, "target_requirement": t_req_g}, "Gravestorm Copy", tgt_g)
	var rip_n: int = int(pa.get("kw_numbers", {}).get("ripple", 0))
	if rip_n > 0 and not bool(card_node.get_meta("is_ripple_copy", false)):
		var rip_lib: Array = library_stack if owner_id == local_player_id else player_libraries.get(owner_id, [])
		var spell_n: String = str(card_node.card_data.get("name", ""))
		var rip_bottom: Array[Node3D] = []
		for _ri in range(mini(rip_n, rip_lib.size())):
			var top_rc: Node3D = rip_lib.pop_back()
			if not is_instance_valid(top_rc): continue
			if str(top_rc.card_data.get("name", "")) == spell_n:
				top_rc.set_meta("is_ripple_copy", true)
				cast_revealed_spell_immediately(top_rc, owner_id, true)
			else:
				rip_bottom.append(top_rc)
		for rb_c in rip_bottom:
			zone_manager.move_to_bottom_library(rb_c)
		zone_manager.update_zone_counters()
	if card_node.has_method("has_keyword") and bool(card_node.has_keyword("demonstrate")) and not bool(card_node.get_meta("is_demonstrate_copy", false)):
		var face_idx_dm: int = int(card_node.get("active_face_index")) if "active_face_index" in card_node else 0
		var eff_dm := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_idx_dm))
		var tgt_dm: Variant = card_node.get_meta("chosen_target") if card_node.has_meta("chosen_target") else null
		var t_req_dm: String = str(card_node.get_meta("target_requirement")) if card_node.has_meta("target_requirement") else ""
		var opp_dm: int = -1
		for op_d in [1, 2, 3, 4]:
			if op_d != owner_id and not is_player_eliminated(op_d): opp_dm = op_d; break
		if opp_dm > 0:
			if owner_id == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
				hud_manager.open_choice_popup("DEMONSTRATE — %s" % str(card_node.card_data.get("name", "Spell")).to_upper(), ["Copy + Let Opponent Copy", "Decline"], func(di: int):
					if di == 0 and is_instance_valid(card_node):
						_finalize_push_ability_to_stack(card_node, {"effect_raw": eff_dm, "target_requirement": t_req_dm}, "Demonstrate Copy", tgt_dm)
						AbilityResolver.execute_effect_text(eff_dm, card_node, tgt_dm, self, opp_dm)
				)
			else:
				_finalize_push_ability_to_stack(card_node, {"effect_raw": eff_dm, "target_requirement": t_req_dm}, "Demonstrate Copy", tgt_dm)
				AbilityResolver.execute_effect_text(eff_dm, card_node, tgt_dm, self, opp_dm)
	if bool(pa.get("has_cascade", false)):
		var cmc_val := int(float(card_node.card_data.get("cmc", 0.0)))
		if cmc_val > 0:
			trigger_cascade_or_discover(owner_id, cmc_val - 1, false)

func trigger_cascade_or_discover(owner_id: int, max_cmc: int, is_discover: bool) -> void:
	var lib: Array = library_stack if owner_id == local_player_id else player_libraries.get(owner_id, [])
	if lib.is_empty(): return
	var exiled_temp: Array[Node3D] = []
	var hit_card: Node3D = null
	while not lib.is_empty():
		var top_c: Node3D = lib.pop_back()
		exiled_temp.append(top_c)
		if not is_instance_valid(top_c): continue
		var tl := MagicRules.get_card_type_line(top_c.card_data).to_lower()
		var cmc_v := int(float(top_c.card_data.get("cmc", 0.0)))
		if not ("land" in tl) and cmc_v <= max_cmc:
			hit_card = top_c
			break
	if hit_card != null:
		exiled_temp.erase(hit_card)
		if hit_card.has_method("make_active"): hit_card.make_active(hit_card.card_data)
		if owner_id == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
			var opts: Array[String] = ["Cast %s for Free" % str(hit_card.card_data.get("name", "Spell")), "Put into Hand" if is_discover else "Put on Bottom"]
			hud_manager.open_choice_popup("DISCOVER" if is_discover else "CASCADE", opts, func(idx: int):
				if idx == 0 and is_instance_valid(hit_card):
					zone_manager.move_to_stack(hit_card)
				elif is_instance_valid(hit_card):
					if is_discover: zone_manager.move_to_hand(hit_card)
					else: zone_manager.move_to_bottom_library(hit_card)
			)
		else:
			zone_manager.move_to_stack(hit_card)
	exiled_temp.shuffle()
	for rem_c in exiled_temp:
		if is_instance_valid(rem_c):
			zone_manager.move_to_bottom_library(rem_c)


func exile_with_alt_mechanic(card_node: Node3D, mode: String, cost_str: String, suspend_n: int = 0) -> void:
	if not is_instance_valid(card_node): return
	var is_inst := MagicRules.can_cast_at_instant_speed(card_node.card_data, 0, local_player_id, self)
	if (mode == "suspend" or mode == "plot") and not is_inst and not turn_manager.can_act_sorcery_speed(local_player_id):
		return
	if not can_pay_and_drain_cost(cost_str, local_player_id): return
	hand_cards.erase(card_node)
	zone_manager.update_hand_positions(true)
	if mode == "foretell":
		card_node.set_meta("foretold", true)
		card_node.set_meta("foretold_turn", turn_manager.turn_number)
	elif mode == "plot":
		card_node.set_meta("plotted", true)
		card_node.set_meta("plotted_turn", turn_manager.turn_number)
	elif mode == "suspend":
		card_node.set_meta("suspended", true)
		if card_node.has_method("modify_named_counter") and suspend_n > 0:
			card_node.modify_named_counter("time", suspend_n)
	zone_manager.move_to_exile(card_node)
	refresh_playable_card_glows()

func cast_from_exile(card_node: Node3D, mode: String, alt_cost: String) -> void:
	if not is_instance_valid(card_node) or not turn_manager.holds_priority(local_player_id): return
	var is_instant := MagicRules.can_cast_at_instant_speed(card_node.card_data, 0, local_player_id, self)
	if mode == "plot" or not is_instant:
		if not turn_manager.can_act_sorcery_speed(local_player_id): return
	if not alt_cost.is_empty() and not can_pay_and_drain_cost(alt_cost, local_player_id):
		return
	card_node.remove_meta("foretold"); card_node.remove_meta("foretold_turn")
	card_node.remove_meta("plotted"); card_node.remove_meta("plotted_turn")
	card_node.remove_meta("suspended")
	exile_stack.erase(card_node)
	zone_manager.move_to_stack(card_node)
	zone_manager.update_zone_counters()

func handle_discard_with_madness(card_node: Node3D, owner_id: int) -> void:
	if not is_instance_valid(card_node): return
	var pa: Dictionary = card_node.parsed_abilities if "parsed_abilities" in card_node else {}
	var mad_cost: String = str(pa.get("madness_cost", ""))
	if mad_cost.is_empty():
		zone_manager.move_to_graveyard(card_node)
		return
	zone_manager.move_to_exile(card_node)
	if owner_id == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
		hud_manager.open_choice_popup("MADNESS — %s" % str(card_node.card_data.get("name", "Card")).to_upper(), ["Cast for Madness (%s)" % mad_cost, "Put into Graveyard"], func(idx: int):
			if not is_instance_valid(card_node): return
			if idx == 0 and can_pay_and_drain_cost(mad_cost, local_player_id):
				exile_stack.erase(card_node)
				zone_manager.move_to_stack(card_node)
			else:
				exile_stack.erase(card_node)
				zone_manager.move_to_graveyard(card_node)
		)
	else:
		if can_pay_and_drain_cost(mad_cost, owner_id):
			player_exile.get(owner_id, []).erase(card_node)
			zone_manager.move_to_stack(card_node)
		else:
			player_exile.get(owner_id, []).erase(card_node)
			zone_manager.move_to_graveyard(card_node)


func push_undo_snapshot() -> void:
	if is_network_multiplayer(): return
	var snap := GameSerializer.serialize_state(self)
	undo_stack.append(snap)
	if undo_stack.size() > 20:
		undo_stack.pop_front()

func undo_last_action() -> bool:
	if is_network_multiplayer() or undo_stack.is_empty(): return false
	var snap: Dictionary = undo_stack.pop_back()
	GameSerializer.restore_state(self, snap)
	return true

func save_game_to_disk(path: String = SAVE_GAME_PATH) -> bool:
	var snap := GameSerializer.serialize_state(self)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if not f: return false
	f.store_string(JSON.stringify(snap))
	return true

func _remove_corrupted_save_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

func load_game_from_disk(path: String = SAVE_GAME_PATH) -> bool:
	if not FileAccess.file_exists(path): return false
	var f := FileAccess.open(path, FileAccess.READ)
	if not f:
		_remove_corrupted_save_file(path)
		return false
	var raw_txt := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(raw_txt) == OK and json.get_data() is Dictionary:
		var state_d: Dictionary = json.get_data()
		var cards_arr: Variant = state_d.get("cards", [])
		if not (cards_arr is Array) or (cards_arr as Array).is_empty():
			_remove_corrupted_save_file(path)
			return false
		var cache: Dictionary = deck_loader._load_deck_cache() if deck_loader else {}
		if cache.is_empty():
			_remove_corrupted_save_file(path)
			return false
		var saved_dks: Variant = state_d.get("deck_keys", {})
		if saved_dks is Dictionary and not (saved_dks as Dictionary).is_empty():
			for dk in (saved_dks as Dictionary).values():
				var dks := str(dk).strip_edges()
				if not dks.is_empty() and not cache.has(dks):
					_remove_corrupted_save_file(path)
					return false
		mulligan_phase_active = false
		GameSerializer.restore_state(self, state_d)
		if saved_dks is Dictionary:
			set_meta("selected_deck_keys", (saved_dks as Dictionary).duplicate())
		if hand_cards.is_empty() and library_stack.is_empty() and battlefield_lands.is_empty() and battlefield_non_lands.is_empty() and command_zone_cards.is_empty():
			_remove_corrupted_save_file(path)
			return false
		if hud_manager:
			if hud_manager.has_method("set_game_setup_complete"):
				hud_manager.set_game_setup_complete(true)
			if hud_manager.has_method("refresh_player_names"):
				hud_manager.refresh_player_names()
			if hud_manager.has_method("update_phase_ui"):
				hud_manager.update_phase_ui()
			if hud_manager.has_method("update_stack_ui"):
				hud_manager.update_stack_ui()
			if hud_manager.has_method("update_mana_ui"):
				hud_manager.update_mana_ui()
			if hud_manager.has_method("refresh_commander_damage_labels"):
				hud_manager.refresh_commander_damage_labels()
		refresh_command_info_stations()
		if zone_manager:
			zone_manager.update_zone_counters()
		if turn_manager:
			EventBus.notify_phase(turn_manager.current_turn_phase)
			EventBus.notify_priority(turn_manager.priority_player_id, turn_manager.priority_passes_count)
		EventBus.notify_stack(active_stack.size())
		return true
	_remove_corrupted_save_file(path)
	return false

var _playable_glow_queued: bool = false

func refresh_playable_card_glows() -> void:
	if _playable_glow_queued: return
	_playable_glow_queued = true
	call_deferred("_do_refresh_playable_card_glows")

func _get_unblocked_attackers(pid: int) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for atk in battlefield_non_lands + battlefield_lands:
		if not is_instance_valid(atk) or not bool(atk.get("is_attacking")): continue
		if get_card_controller_id(atk) != pid: continue
		var is_blk := false
		for blk in battlefield_non_lands + battlefield_lands:
			if is_instance_valid(blk) and bool(blk.get("is_blocking")) and blk.get("blocking_target_creature") == atk:
				is_blk = true
				break
		if not is_blk:
			out.append(atk)
	return out

func _can_cast_via_sneak(card_node: Node3D, face_idx: int, pid: int = local_player_id) -> bool:
	if not is_instance_valid(card_node) or not turn_manager: return false
	if turn_manager.current_turn_phase != TurnManager.TurnPhase.COMBAT_DECLARE_BLOCKERS: return false
	if turn_manager.active_player_id != pid or not turn_manager.holds_priority(pid): return false
	var ol_s := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_idx))
	var pa_s: Dictionary = OracleParser.parse_oracle_text(ol_s)
	var sn_cost: String = str(pa_s.get("kw_costs", {}).get("sneak", ""))
	if sn_cost.is_empty(): return false
	if _get_unblocked_attackers(pid).is_empty(): return false
	return can_player_potentially_afford(sn_cost, pid)

func _is_card_face_playable(card_node: Node3D, face_idx: int, is_commander_zone: bool = false) -> bool:
	var tl := MagicRules.get_card_type_line(card_node.card_data, face_idx).to_lower()
	if "land" in tl and not is_commander_zone:
		return turn_manager.can_act_sorcery_speed(local_player_id) and not land_played_this_turn
	if bool(player_epic_locked.get(local_player_id, false)):
		return false
	if not is_commander_zone and (card_node in hand_cards) and _can_activate_ninjutsu(card_node, local_player_id):
		return true
	if not is_commander_zone and (card_node in hand_cards) and "parsed_abilities" in card_node and turn_manager and turn_manager.current_turn_phase == TurnManager.TurnPhase.UPKEEP and turn_manager.active_player_id == local_player_id:
		var fc_c_p: String = str(card_node.parsed_abilities.get("forecast_cost", ""))
		if not fc_c_p.is_empty() and not card_node.has_meta("forecast_used_" + str(turn_manager.turn_number)) and can_player_potentially_afford(fc_c_p, local_player_id):
			return true
	var can_sneak_now: bool = _can_cast_via_sneak(card_node, face_idx, local_player_id)
	var is_inst: bool = MagicRules.can_cast_at_instant_speed(card_node.card_data, face_idx, local_player_id, self) or can_sneak_now
	if not is_inst and not turn_manager.can_act_sorcery_speed(local_player_id):
		return false
	var raw_cost: String = get_taxed_mana_cost(card_node) if is_commander_zone else str(MagicRules.get_card_attribute(card_node.card_data, "mana_cost", "", face_idx))
	var card_ol_free := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_idx)).to_lower()
	var is_cmdr_free: bool = ("if you control a commander, you may cast this spell without paying its mana cost" in card_ol_free) and has_controlled_commander(local_player_id)
	var ctx := {"type_line": tl, "is_commander": is_commander_zone, "is_activated": false, "is_multicolored": card_node.card_data.get("colors", []).size() > 1}
	if raw_cost.strip_edges().is_empty() and not is_cmdr_free and not can_sneak_now:
		if not is_commander_zone and "parsed_abilities" in card_node:
			var pa_p: Dictionary = card_node.parsed_abilities
			var sp_c_p: String = str(pa_p.get("suspend_cost", ""))
			if int(pa_p.get("suspend_count", 0)) > 0 and not sp_c_p.is_empty() and can_player_potentially_afford(sp_c_p, local_player_id, ctx):
				return true
			var ft_c_p: String = str(pa_p.get("foretell_cost", ""))
			if not ft_c_p.is_empty() and can_player_potentially_afford("{2}", local_player_id, ctx):
				return true
			var pl_c_p: String = str(pa_p.get("plot_cost", ""))
			if not pl_c_p.is_empty() and can_player_potentially_afford(pl_c_p, local_player_id, ctx):
				return true
		return false
	var cost_inc := ContinuousEffectsEngine.get_cost_increase(card_node.card_data, local_player_id, battlefield_lands, battlefield_non_lands)
	var net_red := ContinuousEffectsEngine.get_cost_reduction(card_node.card_data, local_player_id, battlefield_lands, battlefield_non_lands) - cost_inc
	var final_cost := "{0}" if is_cmdr_free else ContinuousEffectsEngine.apply_cost_reduction(raw_cost, net_red)
	var can_afford_any := can_sneak_now or can_player_potentially_afford(final_cost, local_player_id, ctx)
	if not can_afford_any:
		var alt_opts_p := ContinuousEffectsEngine.get_alternative_cast_options(card_node.card_data, local_player_id, battlefield_lands, battlefield_non_lands, card_node in hand_cards)
		var cmd_tax_p := int(commander_cast_counts.get(card_node, 0)) * 2 if is_commander_zone else 0
		for aop in alt_opts_p:
			var a_cost := ContinuousEffectsEngine.apply_cost_reduction(str(aop.get("cost", "{0}")), -(cost_inc + cmd_tax_p))
			if can_player_potentially_afford(a_cost, local_player_id, ctx):
				can_afford_any = true
				break
	if not can_afford_any:
		return false
	if "aura" in tl:
		var pa_aura: Dictionary = card_node.parsed_abilities if ("parsed_abilities" in card_node and face_idx == 0 and not card_node.parsed_abilities.is_empty()) else OracleParser.parse_oracle_text(str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_idx)))
		var enchant_req: String = str(pa_aura.get("enchant_target", "")).strip_edges()
		if enchant_req.is_empty():
			enchant_req = "creature"
		if MagicRules.count_legal_targets(enchant_req, local_player_id, self, card_node) < 1:
			return false
	if "instant" in tl or "sorcery" in tl or "aura" in tl:
		var ol := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_idx)).to_lower()
		var req_cnt := OracleParser.count_required_targets(ol)
		if req_cnt > 0:
			var req_str := OracleParser.extract_target_requirement(ol)
			if not req_str.is_empty() and MagicRules.count_legal_targets(req_str, local_player_id, self, card_node) < req_cnt:
				return false
	return true

func _has_activatable_nonmana_ability(card_node: Node3D) -> bool:
	if not is_instance_valid(card_node) or not card_node.is_on_battlefield: return false
	if "abilities_removed" in card_node and bool(card_node.abilities_removed): return false
	if is_activated_ability_suppressed(card_node): return false
	if get_card_controller_id(card_node) != local_player_id: return false
	var pa: Dictionary = card_node.parsed_abilities if "parsed_abilities" in card_node else {}
	var is_sorc_ok: bool = turn_manager.can_act_sorcery_speed(local_player_id)
	if MagicRules.is_planeswalker(card_node.card_data) and is_sorc_ok and "loyalty_activated_this_turn" in card_node and not bool(card_node.loyalty_activated_this_turn):
		var cur_loy: int = card_node.get_named_counter("loyalty") if card_node.has_method("get_named_counter") else 0
		for lab in pa.get("loyalty_abilities", []):
			var d_s := str(lab.get("delta_str", "0")).replace("−", "-")
			var delta := 0 if "X" in d_s.to_upper() else d_s.to_int()
			if "X" in d_s.to_upper() and cur_loy <= 0 and d_s.begins_with("-"): continue
			if cur_loy + delta >= 0: return true
	var card_act_abs: Array = card_node.get_activated_abilities() if card_node.has_method("get_activated_abilities") else pa.get("activated_abilities", [])
	for ab in card_act_abs:
		var cost_raw := str(ab.get("cost_raw", ""))
		var eff_raw := str(ab.get("effect_raw", ""))
		var eff_l := eff_raw.to_lower()
		if "add " in eff_l: continue
		var restr_chk := MagicRules.can_activate_ability_restrictions(card_node, ab, local_player_id, self)
		if not bool(restr_chk.get("allowed", true)): continue
		var cost_l := cost_raw.to_lower()
		if "{T}" in cost_raw.to_upper() and (card_node.is_tapped or (MagicRules.is_creature(card_node.card_data, 0, card_node) and card_node.has_summoning_sickness)):
			continue
		if "tap enchanted" in cost_l:
			var eh: Node3D = card_node.get("attached_to") as Node3D if ("attached_to" in card_node) else null
			if eh == null or not is_instance_valid(eh) or eh.is_tapped:
				continue
		if "discard " in cost_l:
			var d_req := AbilityResolver._extract_number(cost_l, "discard ")
			if hand_cards.size() < d_req:
				continue
		var rem_rx := MagicRules.rx("remove\\s+(a|an|one|two|three|four|five|\\d+)\\s+([a-z0-9+/\\-]+)\\s+counter")
		var rem_m := rem_rx.search(cost_l)
		if rem_m:
			var w_a := rem_m.get_string(1)
			var r_cnt := w_a.to_int() if w_a.is_valid_int() else int({"a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5}.get(w_a, 1))
			var r_type := rem_m.get_string(2).strip_edges().to_lower()
			var has_cnt := 0
			if r_type == "+1/+1": has_cnt = maxi(0, int(card_node.counter_amount))
			elif r_type == "-1/-1": has_cnt = maxi(0, -int(card_node.counter_amount))
			elif card_node.has_method("get_named_counter"): has_cnt = card_node.get_named_counter(r_type)
			if has_cnt < r_cnt:
				continue
		if "exiled with" in eff_l or "exiled with" in cost_l:
			var linked: Array = card_node.get_meta("linked_exiled_cards") if card_node.has_meta("linked_exiled_cards") else []
			if linked.is_empty(): continue
		var m_cost := ""
		for m in MANA_COST_REGEX.search_all(cost_raw):
			var sym := str(m.get_string(1)).to_upper()
			if sym != "T" and sym != "Q": m_cost += "{" + sym + "}"
		if not can_player_potentially_afford(m_cost, local_player_id, {"is_activated": true}): continue
		var req_cnt := OracleParser.count_required_targets(eff_raw)
		if req_cnt > 0:
			var req_str := str(ab.get("target_requirement", ""))
			if not req_str.is_empty() and MagicRules.count_legal_targets(req_str, local_player_id, self, card_node) < req_cnt:
				continue
		return true
	var eq_cost := parse_equip_cost(str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "")))
	if not eq_cost.is_empty() and is_sorc_ok and can_player_potentially_afford(eq_cost, local_player_id, {"is_activated": true}):
		for cr in battlefield_non_lands:
			if is_instance_valid(cr) and cr != card_node and get_card_controller_id(cr) == local_player_id and MagicRules.is_creature(cr.card_data, 0, cr):
				return true
	return false

func has_any_playable_card() -> bool:
	var can_act_now: bool = (not mulligan_phase_active) and turn_manager != null and turn_manager.holds_priority(local_player_id) and (not has_split_second_on_stack())
	if not can_act_now: return false
	for c in hand_cards:
		if not is_instance_valid(c): continue
		if _is_card_face_playable(c, 0, false): return true
		if MagicRules.has_multiple_faces(c.card_data) and (MagicRules.is_modal_dfc(c.card_data) or MagicRules.is_split(c.card_data) or MagicRules.is_adventure(c.card_data)):
			if _is_card_face_playable(c, 1, false): return true
	for c in command_zone_cards:
		if is_instance_valid(c) and _is_card_face_playable(c, 0, true): return true
	for c in battlefield_non_lands + battlefield_lands:
		if is_instance_valid(c) and _has_activatable_nonmana_ability(c): return true
	for c in graveyard_stack:
		if is_instance_valid(c) and "parsed_abilities" in c:
			var pa: Dictionary = c.parsed_abilities
			var alt_c := str(pa.get("flashback_cost", "")) if not str(pa.get("flashback_cost", "")).is_empty() else (str(pa.get("escape_cost", "")) if not str(pa.get("escape_cost", "")).is_empty() else str(pa.get("unearth_cost", "")))
			if not alt_c.is_empty():
				var is_inst := MagicRules.can_cast_at_instant_speed(c.card_data, 0, local_player_id, self)
				if (is_inst or turn_manager.can_act_sorcery_speed(local_player_id)) and can_player_potentially_afford(alt_c, local_player_id):
					return true
	for c in exile_stack:
		if not is_instance_valid(c): continue
		var is_inst := MagicRules.can_cast_at_instant_speed(c.card_data, 0, local_player_id, self)
		var timing_ok := is_inst or turn_manager.can_act_sorcery_speed(local_player_id)
		if c.has_meta("foretold_turn") and int(c.get_meta("foretold_turn")) < turn_manager.turn_number and timing_ok:
			var ft_c := str(c.parsed_abilities.get("foretell_cost", "")) if "parsed_abilities" in c else ""
			if not ft_c.is_empty() and can_player_potentially_afford(ft_c, local_player_id): return true
		elif c.has_meta("plotted_turn") and int(c.get_meta("plotted_turn")) < turn_manager.turn_number and turn_manager.can_act_sorcery_speed(local_player_id):
			return true
		elif c.has_meta("playable_from_exile") and bool(c.get_meta("playable_from_exile")) and timing_ok and (not c.has_meta("playable_by_pid") or int(c.get_meta("playable_by_pid")) == local_player_id):
			var ex_free1: bool = c.has_meta("cast_without_paying_mana_cost") and bool(c.get_meta("cast_without_paying_mana_cost"))
			if ex_free1 or can_player_potentially_afford(str(c.card_data.get("mana_cost", "")), local_player_id): return true
	return false

func _do_refresh_playable_card_glows() -> void:
	_playable_glow_queued = false
	var can_act_now: bool = (not mulligan_phase_active) and turn_manager != null and turn_manager.holds_priority(local_player_id) and (not has_split_second_on_stack())
	if can_act_now:
		_cached_mana_sources = _collect_untapped_mana_sources(local_player_id)
		_cached_mana_sources_pid = local_player_id
	for c in hand_cards:
		if not is_instance_valid(c) or not c.has_method("set_playable_glow"): continue
		if not can_act_now:
			c.set_playable_glow(false); continue
		var ok := _is_card_face_playable(c, 0, false)
		if not ok and MagicRules.has_multiple_faces(c.card_data) and (MagicRules.is_modal_dfc(c.card_data) or MagicRules.is_split(c.card_data) or MagicRules.is_adventure(c.card_data)):
			ok = _is_card_face_playable(c, 1, false)
		c.set_playable_glow(ok)

	for c in command_zone_cards:
		if not is_instance_valid(c) or not c.has_method("set_playable_glow"): continue
		c.set_playable_glow(can_act_now and _is_card_face_playable(c, 0, true))

	for s_item in active_stack:
		if s_item is Node3D and is_instance_valid(s_item) and s_item.has_method("set_playable_glow"):
			s_item.set_playable_glow(false)
	for c in battlefield_non_lands + battlefield_lands:
		if not is_instance_valid(c): continue
		if c.has_method("set_playable_glow"):
			c.set_playable_glow(can_act_now and _has_activatable_nonmana_ability(c))
		if "attachments" in c:
			for att in c.attachments:
				if is_instance_valid(att) and att.has_method("set_playable_glow"):
					att.set_playable_glow(can_act_now and _has_activatable_nonmana_ability(att))

	for c in graveyard_stack:
		if not is_instance_valid(c) or not c.has_method("set_playable_glow"): continue
		var gy_ok := false
		if can_act_now and "parsed_abilities" in c:
			var pa: Dictionary = c.parsed_abilities
			var alt_c := str(pa.get("flashback_cost", "")) if not str(pa.get("flashback_cost", "")).is_empty() else (str(pa.get("escape_cost", "")) if not str(pa.get("escape_cost", "")).is_empty() else str(pa.get("unearth_cost", "")))
			if not alt_c.is_empty():
				var is_inst := MagicRules.can_cast_at_instant_speed(c.card_data, 0, local_player_id, self)
				if (is_inst or turn_manager.can_act_sorcery_speed(local_player_id)) and can_player_potentially_afford(alt_c, local_player_id):
					gy_ok = true
		c.set_playable_glow(gy_ok)

	for c in exile_stack:
		if not is_instance_valid(c) or not c.has_method("set_playable_glow"): continue
		var ex_ok := false
		if can_act_now:
			var is_inst := MagicRules.can_cast_at_instant_speed(c.card_data, 0, local_player_id, self)
			var timing_ok := is_inst or turn_manager.can_act_sorcery_speed(local_player_id)
			if c.has_meta("foretold_turn") and int(c.get_meta("foretold_turn")) < turn_manager.turn_number and timing_ok:
				var ft_c := str(c.parsed_abilities.get("foretell_cost", "")) if "parsed_abilities" in c else ""
				if not ft_c.is_empty() and can_player_potentially_afford(ft_c, local_player_id): ex_ok = true
			elif c.has_meta("plotted_turn") and int(c.get_meta("plotted_turn")) < turn_manager.turn_number and turn_manager.can_act_sorcery_speed(local_player_id):
				ex_ok = true
			elif c.has_meta("playable_from_exile") and bool(c.get_meta("playable_from_exile")) and timing_ok and (not c.has_meta("playable_by_pid") or int(c.get_meta("playable_by_pid")) == local_player_id):
				var ex_free2: bool = c.has_meta("cast_without_paying_mana_cost") and bool(c.get_meta("cast_without_paying_mana_cost"))
				var ex_c := "{0}" if ex_free2 else str(c.card_data.get("mana_cost", ""))
				if can_player_potentially_afford(ex_c, local_player_id): ex_ok = true
		c.set_playable_glow(ex_ok)
	_cached_mana_sources_pid = -1
	_cached_mana_sources = []
	if can_act_now and turn_manager != null and not turn_manager.has_local_player_interaction():
		turn_manager._schedule_paced_auto_pass()


func get_player_max_hand_size(pid: int) -> int:
	var max_h := 7
	for p in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		var ol := OracleParser.get_active_oracle_text_for_permanent(p).to_lower()
		var ctrl_id := get_card_controller_id(p)
		if ctrl_id == pid:
			if "no maximum hand size" in ol:
				return 999999
			if "maximum hand size is increased by " in ol:
				max_h += AbilityResolver._extract_number(ol, "maximum hand size is increased by ")
			if "your maximum hand size is reduced by " in ol:
				max_h -= AbilityResolver._extract_number(ol, "your maximum hand size is reduced by ")
		else:
			if "each opponent's maximum hand size is reduced by " in ol:
				max_h -= AbilityResolver._extract_number(ol, "maximum hand size is reduced by ")
			if "opponents have no maximum hand size" in ol:
				return 999999
	return maxi(0, max_h)

func _on_main_child_exiting_tree(_node: Node) -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if not is_network_multiplayer():
		call_deferred("resume_gameplay_after_decision")

func is_decision_popup_open() -> bool:
	if not is_inside_tree(): return false
	if hud_manager:
		if hud_manager.active_target_callback.is_valid(): return true
		if hud_manager.search_canvas and is_instance_valid(hud_manager.search_canvas) and not hud_manager.search_canvas.is_queued_for_deletion(): return true
	var tree := get_tree()
	if tree != null:
		for grp_n in tree.get_nodes_in_group("dismissible_popup"):
			if is_instance_valid(grp_n) and not grp_n.is_queued_for_deletion():
				return true
	for n_name in [
		"GenericChoiceUI", "LookAndPickUI", "ScrySurveilUI", "ModalChoiceUI", "FaceChoiceUI",
		"XStepperUI", "TriggerOrderUI", "ProliferateUI", "DiscardHandSizeUI", "ActivatedAbilitiesUI",
		"ManaPopupUI", "SettingsMenuUI", "DeckSelectorUI", "MultiplayerLobbyUI", "CardZoomUI",
		"EventLogUI", "CommanderDamageUI", "GraveyardViewerUI", "ZoneViewerUI", "DamageOrderUI",
		"PutHandToLibraryUI", "DiscardChoiceUI", "MulliganUI", "FirstPlayerChoiceUI",
		"LoadingScreenUI", "StackInspectorUI", "EndGameUI"
	]:
		var n := get_node_or_null(n_name)
		if n and is_instance_valid(n) and not n.is_queued_for_deletion():
			return true
	return false

func resume_gameplay_after_decision() -> void:
	if not is_inside_tree(): return
	if not game_started or mulligan_phase_active or is_decision_popup_open() or turn_manager == null:
		return
	var pid := turn_manager.priority_player_id
	if ai_controller and ai_controller.should_ai_act_on_priority(pid):
		ai_controller.schedule_ai_action(pid)
	elif (pid == local_player_id and not turn_manager.has_local_player_interaction()) or ((not is_network_multiplayer() or network_manager.is_hosting) and not is_human_seat(pid)):
		turn_manager._schedule_paced_auto_pass()
	refresh_playable_card_glows()


func start_first_player_decision() -> void:
	var active_pids: Array[int] = []
	for pid in [1, 2, 3, 4]:
		if not is_player_eliminated(pid):
			active_pids.append(pid)
	if active_pids.size() <= 1:
		starting_player_id = active_pids[0] if not active_pids.is_empty() else 1
		start_mulligan_phase()
		return
	if is_network_multiplayer() and not (network_manager != null and network_manager.is_hosting):
		if hud_manager and hud_manager.has_method("show_dice_roll_banner"):
			hud_manager.show_dice_roll_banner("Waiting for host to decide who goes first...")
		return
	if hud_manager and hud_manager.has_method("open_first_player_choice_popup"):
		hud_manager.open_first_player_choice_popup(active_pids, _on_host_roll_first_player_d20, _on_host_select_first_player)
	else:
		start_mulligan_phase()

func _on_host_select_first_player(pid: int) -> void:
	starting_player_id = pid
	if is_network_multiplayer():
		network_manager.dispatch_game_action("SET_FIRST_PLAYER", {"pid": pid})
	if hud_manager:
		hud_manager.show_toast("P%d (%s) goes first!" % [pid, get_player_display_name(pid)], Color(0.95, 0.78, 0.35, 1.0))
	start_mulligan_phase()

func _on_host_roll_first_player_d20() -> void:
	var contenders: Array[int] = []
	for pid in [1, 2, 3, 4]:
		if not is_player_eliminated(pid):
			contenders.append(pid)
	if contenders.is_empty():
		start_mulligan_phase()
		return
	if not is_network_multiplayer():
		_play_physics_d20_roll_sequence(contenders)
		return
	var rounds: Array = []
	while contenders.size() > 1:
		var r_dict: Dictionary = {}
		var max_val: int = 0
		for pid in contenders:
			var roll_val: int = randi_range(1, 20)
			r_dict[pid] = roll_val
			if roll_val > max_val:
				max_val = roll_val
		rounds.append(r_dict)
		var tied: Array[int] = []
		for pid in contenders:
			if int(r_dict[pid]) == max_val:
				tied.append(pid)
		contenders = tied
	var winner_pid: int = contenders[0]
	network_manager.dispatch_game_action("ROLL_FIRST_PLAYER_D20", {"rounds": rounds, "winner": winner_pid})
	_play_d20_roll_sequence(rounds, winner_pid)

signal _dice_advance_signal()

func _play_physics_d20_roll_sequence(contenders: Array[int]) -> void:
	var floor_body := DiceRoller3D.create_dice_table_floor(self)
	var round_num := 0
	var winner_pid := contenders[0]
	while contenders.size() > 1:
		var msg := "Rolling 20-sided dice for First Player..." if round_num == 0 else "Tie for highest! Re-rolling tied players..."
		if hud_manager and hud_manager.has_method("show_dice_roll_banner"):
			hud_manager.show_dice_roll_banner(msg)
		var active_dice: Dictionary = {}
		for pid in contenders:
			active_dice[pid] = DiceRoller3D.create_physics_d20_body(self, pid)
		EventBus.play_sfx("draw")
		var elapsed := 0.0
		while elapsed < 3.6:
			await get_tree().create_timer(0.1).timeout
			elapsed += 0.1
			if elapsed < 0.65: continue
			var all_stopped := true
			for pid in active_dice.keys():
				var b: RigidBody3D = active_dice[pid]["body"]
				if is_instance_valid(b) and (b.linear_velocity.length() > 0.07 or b.angular_velocity.length() > 0.14):
					all_stopped = false
					break
			if all_stopped: break
		EventBus.play_sfx("tap")
		var max_val := 0
		var r_scores: Dictionary = {}
		var roll_parts: Array[String] = []
		for pid in contenders:
			var b: RigidBody3D = active_dice[pid]["body"]
			var val: int = DiceRoller3D.evaluate_top_d20_face(b, active_dice[pid]["normals"])
			r_scores[pid] = val
			roll_parts.append("P%d: %d" % [pid, val])
			if val > max_val: max_val = val
		var tied: Array[int] = []
		for pid in contenders:
			if int(r_scores[pid]) == max_val: tied.append(pid)
		var is_final_round := (tied.size() <= 1)
		if is_final_round: winner_pid = tied[0]
		var summary := "  |  ".join(roll_parts)
		summary += ("   —   P%d (%s) goes first!" % [winner_pid, get_player_display_name(winner_pid)]) if is_final_round else "   —   Tie for highest!"
		if hud_manager and hud_manager.has_method("show_dice_roll_banner"):
			var btn_lbl := "Continue to Game" if is_final_round else "Re-roll Tied Players"
			hud_manager.show_dice_roll_banner(summary, btn_lbl, func(): _dice_advance_signal.emit())
		await _dice_advance_signal
		for pid in active_dice.keys():
			var b: RigidBody3D = active_dice[pid]["body"]
			if is_instance_valid(b): b.queue_free()
		contenders = tied
		round_num += 1
	if is_instance_valid(floor_body): floor_body.queue_free()
	if hud_manager and hud_manager.has_method("hide_dice_roll_banner"):
		hud_manager.hide_dice_roll_banner()
	starting_player_id = winner_pid
	if hud_manager:
		hud_manager.show_toast("P%d (%s) wins the roll and goes first!" % [winner_pid, get_player_display_name(winner_pid)], Color(0.86, 0.72, 0.36, 1.0))
	start_mulligan_phase()

func _play_d20_roll_sequence(rounds: Array, winner_pid: int) -> void:
	var is_host_or_solo: bool = (not is_network_multiplayer()) or (network_manager != null and network_manager.is_hosting)
	for r_idx in range(rounds.size()):
		var r_dict: Dictionary = rounds[r_idx]
		var msg := "Rolling 20-sided dice for First Player..." if r_idx == 0 else "Tie for highest! Re-rolling tied players..."
		if hud_manager and hud_manager.has_method("show_dice_roll_banner"):
			hud_manager.show_dice_roll_banner(msg)

		var spawned_dice: Array[Node3D] = []
		var roll_parts: Array[String] = []
		var sorted_pids: Array[int] = []
		for pid_k in r_dict.keys():
			sorted_pids.append(int(pid_k))
		sorted_pids.sort()

		for pid in sorted_pids:
			var roll_val: int = int(r_dict[pid]) if r_dict.has(pid) else int(r_dict[str(pid)])
			roll_parts.append("P%d: %d" % [pid, roll_val])

			var die_info := DiceRoller3D.create_d20_die_node()
			var die_node: Node3D = die_info["node"]
			var spin_node: Node3D = die_info["spin"]
			var align_node: Node3D = die_info["align"]
			var normals: Dictionary = die_info["normals"]
			add_child(die_node)
			spawned_dice.append(die_node)

			var land_pos := Vector3(0.0, 0.23, 0.0)
			var seat_yaw: float = 0.0
			if player_playmat_meshes.has(pid) and is_instance_valid(player_playmat_meshes[pid]):
				var pm_node := player_playmat_meshes[pid] as Node3D
				var pm_pos: Vector3 = pm_node.global_position
				seat_yaw = pm_node.global_rotation.y
				var inward := Vector3(-pm_pos.x, 0.0, -pm_pos.z)
				if inward.length() > 0.01:
					inward = inward.normalized() * 0.45
				land_pos = Vector3(pm_pos.x + inward.x, 0.23, pm_pos.z + inward.z)

			var n_face: Vector3 = normals.get(roll_val, Vector3.UP)
			var q_align: Quaternion
			if n_face.dot(Vector3.UP) < -0.999:
				q_align = Quaternion(Vector3.RIGHT, PI)
			else:
				q_align = Quaternion(n_face, Vector3.UP)
			align_node.quaternion = Quaternion(Vector3.UP, seat_yaw) * q_align

			var start_pos := land_pos + Vector3(randf_range(-0.35, 0.35), 1.35, randf_range(-0.30, 0.30))
			die_node.global_position = start_pos
			spin_node.rotation = Vector3(TAU * 2.0 + randf_range(-0.4, 0.4), TAU * 1.5 + randf_range(-0.4, 0.4), TAU * 1.0 + randf_range(-0.4, 0.4))

			var tw := create_tween()
			var mid_pos := start_pos.lerp(land_pos, 0.65) + Vector3(0.0, 0.10, 0.0)
			var bounce_pos := land_pos + Vector3(0.0, 0.13, 0.0)
			tw.set_parallel(true)
			tw.tween_property(spin_node, "rotation", Vector3.ZERO, 1.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(die_node, "global_position", mid_pos, 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.chain().tween_property(die_node, "global_position", land_pos, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.chain().tween_property(die_node, "global_position", bounce_pos, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.chain().tween_property(die_node, "global_position", land_pos, 0.25).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

		EventBus.play_sfx("draw")
		await get_tree().create_timer(1.25).timeout
		EventBus.play_sfx("tap")

		var is_final_round: bool = (r_idx == rounds.size() - 1)
		var summary := "  |  ".join(roll_parts)
		if is_final_round:
			summary += "   —   P%d (%s) goes first!" % [winner_pid, get_player_display_name(winner_pid)]
		else:
			summary += "   —   Tie for highest!"

		if hud_manager and hud_manager.has_method("show_dice_roll_banner"):
			if is_host_or_solo:
				var btn_lbl := "Continue to Game" if is_final_round else "Re-roll Tied Players"
				hud_manager.show_dice_roll_banner(summary, btn_lbl, func():
					if is_network_multiplayer():
						network_manager.dispatch_game_action("DICE_ADVANCE", {})
					_dice_advance_signal.emit()
				)
			else:
				hud_manager.show_dice_roll_banner(summary)

		await _dice_advance_signal
		for d_node in spawned_dice:
			if is_instance_valid(d_node):
				d_node.queue_free()

	if hud_manager and hud_manager.has_method("hide_dice_roll_banner"):
		hud_manager.hide_dice_roll_banner()
	starting_player_id = winner_pid
	if hud_manager:
		hud_manager.show_toast("P%d (%s) wins the roll and goes first!" % [winner_pid, get_player_display_name(winner_pid)], Color(0.86, 0.72, 0.36, 1.0))
	start_mulligan_phase()


func _can_pay_ward_cost(w_cost: String, payer_id: int) -> bool:
	var wl := w_cost.to_lower().strip_edges()
	if "pay " in wl and "life" in wl:
		var l_amt := AbilityResolver._extract_number(wl, "pay ")
		if int(player_life.get(payer_id, 0)) <= l_amt: return false
		modify_life(payer_id, -l_amt)
		return true
	if "discard" in wl:
		var h_arr: Array = hand_cards if payer_id == local_player_id else player_hands.get(payer_id, [])
		if h_arr.is_empty(): return false
		var dc: Node3D = h_arr.pop_back()
		if payer_id == local_player_id: zone_manager.update_hand_positions(true)
		else: zone_manager.update_opponent_hand_positions(payer_id, true)
		_on_card_to_graveyard(dc)
		return true
	if "sacrifice" in wl:
		for p in battlefield_non_lands + battlefield_lands:
			if is_instance_valid(p) and get_card_owner_id(p) == payer_id:
				if "creature" in wl and not MagicRules.is_creature(p.card_data, 0, p): continue
				_on_card_to_graveyard(p)
				return true
		return false
	return can_pay_and_drain_cost(w_cost, payer_id)


func _ensure_table_edge_trim(table_mesh: MeshInstance3D) -> void:
	if not is_instance_valid(table_mesh) or table_mesh.get_node_or_null("TableEdgeTrim") != null:
		return
	var trim_root := Node3D.new()
	trim_root.name = "TableEdgeTrim"
	table_mesh.add_child(trim_root)
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.16, 0.10, 0.06, 1.0)
	trim_mat.roughness = 0.38
	trim_mat.metallic = 0.22
	var aabb := table_mesh.get_aabb()
	var w: float = maxf(8.0, aabb.size.x)
	var d: float = maxf(8.0, aabb.size.z)
	var thick: float = 0.14
	var bars := [
		[Vector3(w + thick * 2.0, 0.08, thick), Vector3(0, 0.01, -d * 0.5 - thick * 0.5)],
		[Vector3(w + thick * 2.0, 0.08, thick), Vector3(0, 0.01, d * 0.5 + thick * 0.5)],
		[Vector3(thick, 0.08, d), Vector3(-w * 0.5 - thick * 0.5, 0.01, 0)],
		[Vector3(thick, 0.08, d), Vector3(w * 0.5 + thick * 0.5, 0.01, 0)]
	]
	for b in bars:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[0]
		mi.mesh = bm
		mi.position = b[1]
		mi.material_override = trim_mat
		trim_root.add_child(mi)

func roll_3d_die_for_player(pid: int, sides: int = 20, reason: String = "") -> int:
	return DiceRoller3D.roll_3d_die_for_player(self, pid, sides, reason)

func flip_3d_coin_for_player(pid: int, reason: String = "") -> bool:
	var is_heads: bool = (randi() % 2 == 0)
	EventBus.play_sfx("dice")
	if event_ledger:
		event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": "P%d flipped %s%s" % [pid, "HEADS" if is_heads else "TAILS", (" — " + reason) if not reason.is_empty() else ""]})
	if get_tree() != null and player_playmat_meshes.has(pid):
		var coin_root := Node3D.new()
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.18; cm.bottom_radius = 0.18; cm.height = 0.032
		mi.mesh = cm
		var c_mat := StandardMaterial3D.new()
		c_mat.albedo_color = Color(0.95, 0.78, 0.24) if is_heads else Color(0.75, 0.78, 0.84)
		c_mat.metallic = 0.85; c_mat.roughness = 0.22
		mi.material_override = c_mat
		coin_root.add_child(mi)
		var lbl := Label3D.new()
		lbl.text = "H" if is_heads else "T"
		lbl.font_size = 56; lbl.outline_size = 0
		lbl.position = Vector3(0, 0.022, 0)
		lbl.rotation_degrees = Vector3(-90, 0, 0)
		coin_root.add_child(lbl)
		MagicRules.apply_label3d_shadow(lbl, Vector3(0.008, -0.010, -0.001), 0.78)
		add_child(coin_root)
		var land_pos := Vector3(0.0, 0.08, 0.0)
		if is_instance_valid(player_playmat_meshes[pid]):
			var pm_node := player_playmat_meshes[pid] as Node3D
			var pm_pos := pm_node.global_position
			var inward := Vector3(-pm_pos.x, 0.0, -pm_pos.z)
			if inward.length() > 0.01: inward = inward.normalized() * 0.45
			land_pos = Vector3(pm_pos.x + inward.x, 0.08, pm_pos.z + inward.z)
		coin_root.global_position = land_pos + Vector3(0, 1.35, 0)
		coin_root.rotation = Vector3(TAU * 3.0, 0, 0)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(coin_root, "rotation", Vector3.ZERO, 0.95).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(coin_root, "global_position", land_pos, 0.95).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		get_tree().create_timer(2.4).timeout.connect(func():
			if is_instance_valid(coin_root): coin_root.queue_free()
		)
	return is_heads


func _setup_room_environment() -> void:
	RoomEnvironment3D.setup_room(self)
