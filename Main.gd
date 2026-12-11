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
var lands_played_this_turn: int = 0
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
var completed_dungeons: Dictionary = {1: 0, 2: 0, 3: 0, 4: 0}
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
var player_attraction_decks: Dictionary = {1: [], 2: [], 3: [], 4: []}
var player_junkyards: Dictionary = {1: [], 2: [], 3: [], 4: []}
var command_info_stations: Dictionary = {}
var _sba_queued: bool = false
var _cached_mana_sources_pid: int = -1
var _cached_mana_sources: Array = []
const TABLE_SETTINGS_PATH := "user://table_settings.json"
const TABLE_SURFACES := ["dark_slate", "wood", "starfield", "crimson_velvet", "emerald_marble", "obsidian_grid", "parchment", "marble", "frosted_glass", "grassy_field", "sand", "dirt", "ocean"]
var current_playmat_theme: String = "dark_slate"
var organic_card_jitter: bool = true
var _active_table_mat: StandardMaterial3D = null
var _surface_anim_t: float = 0.0
var suppress_combat_damage_popups: bool = false
var _had_arcs_last_frame: bool = false
var players_damaged_this_turn: Dictionary = {}
var eot_mana_bonuses: Array[Dictionary] = []
var match_stats: Dictionary = {1: {"damage_dealt": 0, "spells_cast": 0, "cards_drawn": 0}, 2: {"damage_dealt": 0, "spells_cast": 0, "cards_drawn": 0}, 3: {"damage_dealt": 0, "spells_cast": 0, "cards_drawn": 0}, 4: {"damage_dealt": 0, "spells_cast": 0, "cards_drawn": 0}}
const COLOR_IDENTITY_PRESETS := [
	# 5 Mono-Color
	{"id": "w_plains", "name": "Plains — Bastion of Order", "subtitle": "Order, Protection, Valor", "group": "Mono-Color (5)", "pips": ["W"], "c1": Color(0.62, 0.55, 0.40), "c2": Color(0.88, 0.82, 0.66), "c3": Color(0.42, 0.36, 0.26), "acc": Color(0.96, 0.80, 0.36), "style": "sunburst"},
	{"id": "u_island", "name": "Island — Tide of Knowledge", "subtitle": "Intellect, Illusion, Tempo", "group": "Mono-Color (5)", "pips": ["U"], "c1": Color(0.05, 0.11, 0.28), "c2": Color(0.12, 0.34, 0.66), "c3": Color(0.04, 0.20, 0.42), "acc": Color(0.45, 0.85, 1.00), "style": "astrolabe"},
	{"id": "b_swamp", "name": "Swamp — Ambition's Abyss", "subtitle": "Power, Sacrifice, Death", "group": "Mono-Color (5)", "pips": ["B"], "c1": Color(0.06, 0.04, 0.10), "c2": Color(0.20, 0.10, 0.28), "c3": Color(0.10, 0.08, 0.14), "acc": Color(0.76, 0.54, 0.94), "style": "eclipse"},
	{"id": "r_mountain", "name": "Mountain — Heart of Fury", "subtitle": "Freedom, Passion, Chaos", "group": "Mono-Color (5)", "pips": ["R"], "c1": Color(0.24, 0.04, 0.04), "c2": Color(0.56, 0.12, 0.08), "c3": Color(0.14, 0.06, 0.08), "acc": Color(1.00, 0.56, 0.20), "style": "magma"},
	{"id": "g_forest", "name": "Forest — Primal Canopy", "subtitle": "Growth, Instinct, Harmony", "group": "Mono-Color (5)", "pips": ["G"], "c1": Color(0.04, 0.16, 0.08), "c2": Color(0.12, 0.40, 0.20), "c3": Color(0.08, 0.24, 0.10), "acc": Color(0.62, 0.92, 0.45), "style": "canopy"},

	# 10 Ravnica Guilds (2-Color)
	{"id": "wu_azorius", "name": "Azorius — Law & Sky", "subtitle": "Legislation, Flight, Control", "group": "Ravnica Guilds — 2-Color (10)", "pips": ["W", "U"], "c1": Color(0.16, 0.30, 0.56), "c2": Color(0.78, 0.82, 0.88), "c3": Color(0.10, 0.18, 0.36), "acc": Color(0.90, 0.78, 0.42), "style": "azorius"},
	{"id": "ub_dimir", "name": "Dimir — Veil of Secrets", "subtitle": "Espionage, Mill, Shadows", "group": "Ravnica Guilds — 2-Color (10)", "pips": ["U", "B"], "c1": Color(0.05, 0.08, 0.18), "c2": Color(0.14, 0.22, 0.36), "c3": Color(0.16, 0.08, 0.26), "acc": Color(0.36, 0.76, 0.88), "style": "dimir"},
	{"id": "br_rakdos", "name": "Rakdos — Carnival of Ash", "subtitle": "Spectacle, Sacrifice, Fury", "group": "Ravnica Guilds — 2-Color (10)", "pips": ["B", "R"], "c1": Color(0.10, 0.04, 0.07), "c2": Color(0.52, 0.08, 0.12), "c3": Color(0.20, 0.06, 0.12), "acc": Color(0.98, 0.42, 0.18), "style": "rakdos"},
	{"id": "rg_gruul", "name": "Gruul — Wild Stampede", "subtitle": "Untamed Fury, Beasts, Clans", "group": "Ravnica Guilds — 2-Color (10)", "pips": ["R", "G"], "c1": Color(0.38, 0.14, 0.07), "c2": Color(0.14, 0.36, 0.15), "c3": Color(0.22, 0.18, 0.10), "acc": Color(0.96, 0.58, 0.22), "style": "gruul"},
	{"id": "gw_selesnya", "name": "Selesnya — Conclave Chorus", "subtitle": "Harmony, Tokens, Worldsoul", "group": "Ravnica Guilds — 2-Color (10)", "pips": ["G", "W"], "c1": Color(0.10, 0.34, 0.18), "c2": Color(0.84, 0.80, 0.64), "c3": Color(0.22, 0.48, 0.24), "acc": Color(0.92, 0.78, 0.34), "style": "selesnya"},
	{"id": "wb_orzhov", "name": "Orzhov — Gilded Syndicate", "subtitle": "Wealth, Debt, Aristocracy", "group": "Ravnica Guilds — 2-Color (10)", "pips": ["W", "B"], "c1": Color(0.09, 0.08, 0.12), "c2": Color(0.76, 0.72, 0.66), "c3": Color(0.22, 0.16, 0.24), "acc": Color(0.92, 0.74, 0.28), "style": "orzhov"},
	{"id": "ur_izzet", "name": "Izzet — Stormforge", "subtitle": "Invention, Spells, Lightning", "group": "Ravnica Guilds — 2-Color (10)", "pips": ["U", "R"], "c1": Color(0.08, 0.22, 0.52), "c2": Color(0.56, 0.12, 0.18), "c3": Color(0.16, 0.10, 0.34), "acc": Color(0.40, 0.88, 1.00), "style": "izzet"},
	{"id": "bg_golgari", "name": "Golgari — Rot & Renewal", "subtitle": "Life Cycle, Graveyard, Swarm", "group": "Ravnica Guilds — 2-Color (10)", "pips": ["B", "G"], "c1": Color(0.07, 0.11, 0.08), "c2": Color(0.16, 0.36, 0.18), "c3": Color(0.18, 0.10, 0.22), "acc": Color(0.56, 0.90, 0.36), "style": "golgari"},
	{"id": "rw_boros", "name": "Boros — Legion's Dawn", "subtitle": "Righteous Fury, Valor, War", "group": "Ravnica Guilds — 2-Color (10)", "pips": ["R", "W"], "c1": Color(0.56, 0.12, 0.12), "c2": Color(0.88, 0.82, 0.72), "c3": Color(0.32, 0.14, 0.14), "acc": Color(0.98, 0.76, 0.26), "style": "boros"},
	{"id": "gu_simic", "name": "Simic — Living Helix", "subtitle": "Evolution, Adaptation, Bio-Magic", "group": "Ravnica Guilds — 2-Color (10)", "pips": ["G", "U"], "c1": Color(0.05, 0.24, 0.34), "c2": Color(0.12, 0.48, 0.36), "c3": Color(0.06, 0.36, 0.46), "acc": Color(0.38, 0.96, 0.82), "style": "simic"},

	# 5 Alara Shards (3-Color Allied)
	{"id": "gwu_bant", "name": "Bant — Honor & Sigils", "subtitle": "Grace, Knighthood, Exalted", "group": "Alara Shards — 3-Color (5)", "pips": ["G", "W", "U"], "c1": Color(0.12, 0.36, 0.26), "c2": Color(0.78, 0.82, 0.76), "c3": Color(0.16, 0.38, 0.64), "acc": Color(0.94, 0.80, 0.36), "style": "bant"},
	{"id": "wub_esper", "name": "Esper — Etherium Lattice", "subtitle": "Perfection, Artifacts, Control", "group": "Alara Shards — 3-Color (5)", "pips": ["W", "U", "B"], "c1": Color(0.10, 0.14, 0.24), "c2": Color(0.68, 0.74, 0.82), "c3": Color(0.14, 0.26, 0.48), "acc": Color(0.52, 0.90, 1.00), "style": "esper"},
	{"id": "ubr_grixis", "name": "Grixis — Necropolis", "subtitle": "Domination, Unearth, Cruelty", "group": "Alara Shards — 3-Color (5)", "pips": ["U", "B", "R"], "c1": Color(0.10, 0.06, 0.16), "c2": Color(0.46, 0.08, 0.16), "c3": Color(0.10, 0.18, 0.40), "acc": Color(0.90, 0.38, 0.56), "style": "grixis"},
	{"id": "brg_jund", "name": "Jund — Apex Predators", "subtitle": "Survival, Devour, Savagery", "group": "Alara Shards — 3-Color (5)", "pips": ["B", "R", "G"], "c1": Color(0.12, 0.07, 0.06), "c2": Color(0.48, 0.12, 0.08), "c3": Color(0.10, 0.30, 0.12), "acc": Color(0.96, 0.60, 0.22), "style": "jund"},
	{"id": "rgw_naya", "name": "Naya — Behemoth Sun", "subtitle": "Reverence, Titans, Jungle", "group": "Alara Shards — 3-Color (5)", "pips": ["R", "G", "W"], "c1": Color(0.44, 0.16, 0.10), "c2": Color(0.16, 0.42, 0.18), "c3": Color(0.84, 0.76, 0.56), "acc": Color(0.98, 0.76, 0.28), "style": "naya"},

	# 5 Tarkir Wedges (3-Color Enemy)
	{"id": "wbg_abzan", "name": "Abzan — Kin-Tree Endurance", "subtitle": "Endurance, Ancestors, Fortress", "group": "Tarkir Wedges — 3-Color (5)", "pips": ["W", "B", "G"], "c1": Color(0.14, 0.18, 0.12), "c2": Color(0.70, 0.64, 0.48), "c3": Color(0.14, 0.28, 0.16), "acc": Color(0.86, 0.72, 0.34), "style": "abzan"},
	{"id": "urw_jeskai", "name": "Jeskai — Mystic Prowess", "subtitle": "Enlightenment, Discipline, Tempo", "group": "Tarkir Wedges — 3-Color (5)", "pips": ["U", "R", "W"], "c1": Color(0.14, 0.28, 0.54), "c2": Color(0.78, 0.76, 0.72), "c3": Color(0.54, 0.14, 0.16), "acc": Color(0.96, 0.80, 0.40), "style": "jeskai"},
	{"id": "bgu_sultai", "name": "Sultai — Opulent Delve", "subtitle": "Ruthlessness, Opulence, Grave", "group": "Tarkir Wedges — 3-Color (5)", "pips": ["B", "G", "U"], "c1": Color(0.06, 0.14, 0.16), "c2": Color(0.12, 0.38, 0.28), "c3": Color(0.18, 0.10, 0.28), "acc": Color(0.42, 0.90, 0.70), "style": "sultai"},
	{"id": "rwb_mardu", "name": "Mardu — Thunder Horde", "subtitle": "Speed, Raid, Conquering Fury", "group": "Tarkir Wedges — 3-Color (5)", "pips": ["R", "W", "B"], "c1": Color(0.16, 0.06, 0.08), "c2": Color(0.56, 0.12, 0.14), "c3": Color(0.78, 0.74, 0.68), "acc": Color(0.96, 0.68, 0.24), "style": "mardu"},
	{"id": "gur_temur", "name": "Temur — Frontier Ferocity", "subtitle": "Savagery, Elements, Wisdom", "group": "Tarkir Wedges — 3-Color (5)", "pips": ["G", "U", "R"], "c1": Color(0.08, 0.26, 0.36), "c2": Color(0.14, 0.38, 0.22), "c3": Color(0.52, 0.16, 0.12), "acc": Color(0.56, 0.90, 0.96), "style": "temur"},

	# 5 Four-Color Identities (Sans-Color / Nephilim)
	{"id": "wubr_yore", "name": "Yore — Grand Artifice", "subtitle": "Sans-Green: Artifice & Control", "group": "Four-Color Identities (5)", "pips": ["W", "U", "B", "R"], "c1": Color(0.14, 0.18, 0.32), "c2": Color(0.50, 0.14, 0.18), "c3": Color(0.74, 0.74, 0.78), "acc": Color(0.92, 0.76, 0.36), "style": "yore"},
	{"id": "ubrg_glint", "name": "Glint — Untamed Chaos", "subtitle": "Sans-White: Chaos & Cascade", "group": "Four-Color Identities (5)", "pips": ["U", "B", "R", "G"], "c1": Color(0.08, 0.14, 0.28), "c2": Color(0.48, 0.12, 0.22), "c3": Color(0.12, 0.38, 0.22), "acc": Color(0.46, 0.92, 0.86), "style": "glint"},
	{"id": "brgw_dune", "name": "Dune — Endless Legion", "subtitle": "Sans-Blue: Aggression & Swarm", "group": "Four-Color Identities (5)", "pips": ["B", "R", "G", "W"], "c1": Color(0.24, 0.12, 0.08), "c2": Color(0.52, 0.16, 0.12), "c3": Color(0.24, 0.42, 0.20), "acc": Color(0.94, 0.78, 0.38), "style": "dune"},
	{"id": "rgwu_ink", "name": "Ink — Radiant Altruism", "subtitle": "Sans-Black: Altruism & Spells", "group": "Four-Color Identities (5)", "pips": ["R", "G", "W", "U"], "c1": Color(0.16, 0.34, 0.54), "c2": Color(0.22, 0.46, 0.26), "c3": Color(0.78, 0.32, 0.22), "acc": Color(0.98, 0.86, 0.50), "style": "ink"},
	{"id": "gwub_witch", "name": "Witch — Apex Growth", "subtitle": "Sans-Red: Growth & Proliferate", "group": "Four-Color Identities (5)", "pips": ["G", "W", "U", "B"], "c1": Color(0.08, 0.16, 0.20), "c2": Color(0.14, 0.38, 0.28), "c3": Color(0.64, 0.72, 0.76), "acc": Color(0.58, 0.94, 0.68), "style": "witch"},

	# 5-Color & Colorless
	{"id": "wubrg_prismatic", "name": "Prismatic — Five-Color Convergence", "subtitle": "WUBRG: Domain & Coalition", "group": "Five-Color & Colorless (2)", "pips": ["W", "U", "B", "R", "G"], "c1": Color(0.10, 0.09, 0.18), "c2": Color(0.26, 0.18, 0.38), "c3": Color(0.16, 0.24, 0.32), "acc": Color(0.98, 0.82, 0.34), "style": "wubrg"},
	{"id": "c_wastes", "name": "Wastes — Blind Eternities", "subtitle": "Colorless: Eldrazi & Hedrons", "group": "Five-Color & Colorless (2)", "pips": ["C"], "c1": Color(0.12, 0.14, 0.18), "c2": Color(0.32, 0.36, 0.42), "c3": Color(0.20, 0.24, 0.30), "acc": Color(0.74, 0.88, 0.96), "style": "wastes"},
]
const BUILTIN_SLEEVE_PRESETS := COLOR_IDENTITY_PRESETS
const BUILTIN_PLAYMAT_PRESETS := COLOR_IDENTITY_PRESETS
class StackObject extends RefCounted:
	var name: String = ""
	var effect_text: String = ""
	var source_card: Node3D = null
	var controller_id: int = 1
	var target_ref = null
	var target_requirement: String = ""
	var intervening_if_condition: String = "" 

var mana_system := ManaSystem.new()
var targeting_arcs := TargetingArcManager.new()
var controller_input := ControllerInputHandler.new()
var table_visuals := TableVisualsManager.new()
var commander_cast_counts: Dictionary = {}
var player_commander_cards: Dictionary = {}
var player_max_command_slots: Dictionary = {}
var player_companion_used: Dictionary = {1: false, 2: false, 3: false, 4: false}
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
var action_delay_seconds: float = 1.0
const GAMEPLAY_SETTINGS_PATH := "user://gameplay_settings.json"

func _load_gameplay_settings() -> void:
	if not FileAccess.file_exists(GAMEPLAY_SETTINGS_PATH): return
	var f := FileAccess.open(GAMEPLAY_SETTINGS_PATH, FileAccess.READ)
	if not f: return
	var data: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if data is Dictionary and data.has("action_delay_seconds"):
		action_delay_seconds = clampf(float(data["action_delay_seconds"]), 0.5, 5.0)

func set_action_delay_seconds(val: float) -> void:
	action_delay_seconds = clampf(val, 0.5, 5.0)
	var f := FileAccess.open(GAMEPLAY_SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"action_delay_seconds": action_delay_seconds}))
		f.close()

func get_commander_color_identity(pid: int) -> Array[String]:
	return mana_system.get_commander_color_identity(pid)
func _ready() -> void:
	mana_system.setup(self)
	targeting_arcs.setup(self)
	controller_input.setup(self)
	table_visuals.setup(self)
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
	_load_gameplay_settings()
	_load_keybinds()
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

func get_apnap_player_order(only_living: bool = true) -> Array[int]:
	var order: Array[int] = []
	var cur_p: int = turn_manager.active_player_id if turn_manager else 1
	for _i in range(4):
		if not (cur_p in order):
			if not only_living or (not is_player_eliminated(cur_p) and int(player_life.get(cur_p, 0)) > 0):
				order.append(cur_p)
		cur_p = turn_manager.get_next_player_id(cur_p) if turn_manager else ((cur_p % 4) + 1)
	return order

func concede_game(pid: int = -1, from_network: bool = false) -> void:
	if pid <= 0: pid = local_player_id
	if not from_network and is_network_multiplayer():
		pid = local_player_id
		if is_player_eliminated(pid): return
		network_manager.dispatch_game_action("PLAYER_CONCEDED", {"pid": pid})
	if is_player_eliminated(pid): return
	# CR 101.1 / 104.3a: A player can concede the game at any time regardless of card effects
	_eliminate_player(pid)
	if hud_manager and hud_manager.has_method("show_toast"):
		hud_manager.show_toast("%s conceded the game." % get_player_display_name(pid), Color(0.95, 0.55, 0.35, 1.0))
	var alive_pids: Array[int] = []
	for p_chk in [1, 2, 3, 4]:
		if not is_player_eliminated(p_chk) and int(player_life.get(p_chk, 0)) > 0:
			alive_pids.append(p_chk)
	if is_network_multiplayer() and network_manager != null and network_manager.is_hosting:
		sync_network_state()
	if pid == local_player_id or alive_pids.size() <= 1:
		game_over_shown = true
		var winner_pid: int = alive_pids[0] if alive_pids.size() == 1 else (2 if pid == 1 else 1)
		var won: bool = (pid != local_player_id and local_player_id in alive_pids)
		if event_ledger:
			event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": "Game Over — %s wins (Concession)" % get_player_display_name(winner_pid)})
		if hud_manager and hud_manager.has_method("show_game_over_screen"):
			hud_manager.show_game_over_screen(won, "%s conceded the game." % get_player_display_name(pid), match_stats if "match_stats" in self else {})
	else:
		if hud_manager and hud_manager.has_method("update_phase_ui"):
			hud_manager.update_phase_ui()
		call_deferred("resume_gameplay_after_decision")

func _eliminate_player(pid: int) -> void:
	eliminated_players[pid] = true
	if ai_controller and ai_controller.has_method("record_player_eliminated"):
		ai_controller.record_player_eliminated(pid, turn_manager.turn_number if turn_manager else 1)
	player_life[pid] = mini(0, int(player_life.get(pid, 0)))
	# CR 800.4a: End control effects pid created, exile permanents pid put onto BF from others, remove owned objects
	for perm in (battlefield_lands + battlefield_non_lands).duplicate():
		if not is_instance_valid(perm): continue
		var own_p: int = get_card_owner_id(perm)
		var ctrl_p: int = get_card_controller_id(perm)
		if own_p == pid:
			zone_manager.remove_from_battlefield(perm)
			perm.visible = false
		elif perm.has_meta("control_override_player_id") and int(perm.get_meta("control_override_player_id")) == pid:
			perm.remove_meta("control_override_player_id")
			if "layer_controller_id" in perm: perm.layer_controller_id = -1
		elif ctrl_p == pid:
			zone_manager.move_to_exile(perm)
	for z_arr in [player_hands.get(pid, []), player_graveyards.get(pid, []), player_exile.get(pid, []), player_libraries.get(pid, []), player_command_zones.get(pid, [])]:
		if z_arr is Array:
			for zc in z_arr:
				if zc is Node3D and is_instance_valid(zc): zc.visible = false
			z_arr.clear()
	for s_item in active_stack.duplicate():
		if s_item is Node3D and is_instance_valid(s_item) and get_card_owner_id(s_item) == pid:
			active_stack.erase(s_item)
			s_item.visible = false
		elif not (s_item is Node3D) and int(s_item.controller_id) == pid:
			active_stack.erase(s_item)
	# CR 722.4 / 725.4: Pass Monarch or Initiative if held by eliminated player
	var fallback_p: int = turn_manager.active_player_id if turn_manager else 1
	if is_player_eliminated(fallback_p):
		fallback_p = 0
		for cand_p in [1, 2, 3, 4]:
			if not is_player_eliminated(cand_p):
				fallback_p = cand_p; break
	if monarch_player_id == pid:
		set_monarch(fallback_p)
	if initiative_player_id == pid:
		initiative_player_id = fallback_p
	ContinuousEffectsEngine.recalculate_layers(battlefield_lands, battlefield_non_lands, self)
	zone_manager.update_battlefield_positions(true)
	zone_manager.update_zone_counters()
	refresh_command_info_stations()
	EventBus.notify_stack(active_stack.size())

	if is_network_multiplayer() and network_manager != null:
		network_manager.seat_yielding.erase(pid)
	_net_mulligan_ready[pid] = true
	var alive: Array[int] = []
	for p in [1, 2, 3, 4]:
		if not is_player_eliminated(p): alive.append(p)
	if alive.size() > 1 and turn_manager != null:
		var next_alive: int = turn_manager.get_next_player_id(pid)
		if turn_manager.active_player_id == pid:
			turn_manager.active_player_id = next_alive
			turn_manager.priority_player_id = next_alive
			turn_manager.current_turn_phase = TurnManager.TurnPhase.UNTAP
			turn_manager.priority_passes_count = 0
			turn_manager.turn_number += 1
			turn_manager._mark_priority_changed()
			turn_manager.enter_current_phase()
		elif turn_manager.priority_player_id == pid:
			turn_manager.priority_player_id = next_alive
			turn_manager._mark_priority_changed()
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

func advance_dungeon_for_player(pid: int, dungeon_name: String = "") -> void:
	DungeonManager.venture(self, pid, dungeon_name)
	refresh_command_info_stations()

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
	return table_visuals._get_rounded_playmat_base_mesh()
func _create_playmat_art_material(tex: Texture2D) -> ShaderMaterial:
	return table_visuals._create_playmat_art_material(tex)
func _get_default_player_playmat_texture() -> Texture2D:
	return table_visuals._get_default_player_playmat_texture()
func _generate_cosmetic_image(kind: String, preset: Dictionary) -> Image:
	return table_visuals._generate_cosmetic_image(kind, preset)
func ensure_builtin_cosmetic_file(kind: String, preset: Dictionary) -> String:
	return table_visuals.ensure_builtin_cosmetic_file(kind, preset)
func get_builtin_cosmetics_list(kind: String) -> Array[Dictionary]:
	return table_visuals.get_builtin_cosmetics_list(kind)
func ensure_builtin_cosmetic_by_path(file_path: String) -> void:
	table_visuals.ensure_builtin_cosmetic_by_path(file_path)
func open_cosmetic_gallery_modal(parent_canvas: Node, kind: String, current_path: String, on_selected: Callable, on_custom_requested: Callable) -> void:
	table_visuals.open_cosmetic_gallery_modal(parent_canvas, kind, current_path, on_selected, on_custom_requested)
func assign_random_ai_cosmetics(ai_pids: Array) -> void:
	table_visuals.assign_random_ai_cosmetics(ai_pids)
func _load_player_playmats() -> void:
	table_visuals._load_player_playmats()
func _save_player_playmats() -> void:
	table_visuals._save_player_playmats()
func set_player_playmat(pid: int, file_path: String, save_to_disk: bool = true) -> void:
	table_visuals.set_player_playmat(pid, file_path, save_to_disk)
func _load_player_sleeves() -> void:
	table_visuals._load_player_sleeves()
func _save_player_sleeves() -> void:
	table_visuals._save_player_sleeves()
func update_command_zone_frame(pid: int) -> void:
	if table_visuals and table_visuals.has_method("update_command_zone_frame"):
		table_visuals.update_command_zone_frame(pid)
func get_player_sleeve_texture(pid: int) -> Texture2D:
	return table_visuals.get_player_sleeve_texture(pid)
func set_player_sleeve(pid: int, file_path: String, save_to_disk: bool = true) -> Texture2D:
	return table_visuals.set_player_sleeve(pid, file_path, save_to_disk)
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
	targeting_arcs._setup_targeting_arcs()
var _net_heartbeat_accum: float = 0.0

func _process(delta: float) -> void:
	_update_controller_cursor(delta)
	_update_targeting_arcs()
	if is_network_multiplayer() and network_manager != null and network_manager.is_hosting and game_started and not mulligan_phase_active and not game_over_shown:
		_net_heartbeat_accum += delta
		if _net_heartbeat_accum >= 3.0:
			_net_heartbeat_accum = 0.0
			network_manager.dispatch_game_action("SYNC_HEARTBEAT", {
				"seq": maxi(_net_state_seq, _expected_net_seq),
				"checksum": NetworkManager.compute_state_checksum(self)
			})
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
	targeting_arcs.update_targeting_arcs()
func _update_targeting_arcs() -> void:
	targeting_arcs._update_targeting_arcs()
func _resolve_target_world_pos(target_val: Variant) -> Variant:
	return targeting_arcs._resolve_target_world_pos(target_val)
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
	table_visuals._setup_zone_anchors()
func _create_zone_click_area(anchor: Node3D, pid: int, zone_kind: String) -> void:
	table_visuals._create_zone_click_area(anchor, pid, zone_kind)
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
	return table_visuals._create_anchor(node_name, pos)
func _create_anchor_child(node_name: String, pos: Vector3, parent: Node) -> Node3D:
	return table_visuals._create_anchor_child(node_name, pos, parent)
func _get_zone_bezier_mat() -> ShaderMaterial:
	return table_visuals._get_zone_bezier_mat()
func _create_3d_label(label_name: String, parent_node: Node3D, modulate_color: Color, offset := Vector3(0.0, 0.4, 0.0)) -> Label3D:
	return table_visuals._create_3d_label(label_name, parent_node, modulate_color, offset)
func _setup_command_info_stations() -> void:
	table_visuals._setup_command_info_stations()
func record_match_stat(pid: int, key: String, delta: int = 1) -> void:
	if not match_stats.has(pid):
		match_stats[pid] = {"damage_dealt": 0, "spells_cast": 0, "cards_drawn": 0}
	match_stats[pid][key] = int(match_stats[pid].get(key, 0)) + delta

func _load_table_settings() -> void:
	table_visuals._load_table_settings()
func _save_table_settings() -> void:
	table_visuals._save_table_settings()
func apply_playmat_theme(theme_id: String, _unused: String = "") -> void:
	table_visuals.apply_playmat_theme(theme_id, _unused)
func spawn_impact_vfx(world_pos: Vector3, col: Color, scale_mult: float = 1.0) -> void:
	table_visuals.spawn_impact_vfx(world_pos, col, scale_mult)
func spawn_floating_3d_text(target: Variant, text_str: String, col: Color) -> void:
	table_visuals.spawn_floating_3d_text(target, text_str, col)
func refresh_command_info_stations() -> void:
	table_visuals.refresh_command_info_stations()
func setup_tabletop_layout() -> void:
	table_visuals.setup_tabletop_layout()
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
			if shader_tex is Texture2D and shader_tex != Card3D.get_default_card_back_texture():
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
	if amount > 0:
		if not RulesReplacementAndStatic.can_player_gain_life(player_id, self):
			return
		amount = RulesReplacementAndStatic.apply_life_gain_replacements(player_id, amount, self)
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
	mana_system.empty_mana_pool()
func parse_equip_cost(oracle_text: String) -> String:
	var result := EQUIP_COST_REGEX.search(oracle_text)
	return result.get_string(1) if result else ""

func get_taxed_mana_cost(card_node: Node3D) -> String:
	return mana_system.get_taxed_mana_cost(card_node)
func queue_state_based_actions() -> void:
	if _sba_queued: return
	_sba_queued = true
	call_deferred("_run_queued_sba")

func _run_queued_sba() -> void:
	_sba_queued = false
	run_state_based_actions()

var _is_running_sba: bool = false

func run_state_based_actions() -> void:
	if _is_running_sba:
		return
	_is_running_sba = true
	_run_state_based_actions_inner()
	_is_running_sba = false

func _run_state_based_actions_inner() -> void:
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

	# CR 704.3: Loop core SBAs until no SBA is performed (max 8 iterations)
	for _sba_iter in range(8):
		if _sba_iter > 0:
			ContinuousEffectsEngine.recalculate_layers(battlefield_lands, battlefield_non_lands, self)
		var sba_did_act := _run_core_sba_pass()
		if not sba_did_act:
			break

	# CR 903.9a: Commander in Graveyard or Exile moves to Command Zone as a State-Based Action (after DIE triggers fire)
	var cmd_pools: Array = [
		[graveyard_stack, "Graveyard", local_player_id],
		[exile_stack, "Exile", local_player_id]
	]
	for op_c in [1, 2, 3, 4]:
		if op_c != local_player_id:
			cmd_pools.append([player_graveyards.get(op_c, []), "Graveyard", op_c])
			cmd_pools.append([player_exile.get(op_c, []), "Exile", op_c])
	for cp in cmd_pools:
		var arr_c: Array = cp[0]
		var z_name_c: String = str(cp[1])
		var p_c: int = int(cp[2])
		for c_sba in arr_c.duplicate():
			if not is_instance_valid(c_sba): continue
			if c_sba.has_meta("is_commander") and bool(c_sba.get_meta("is_commander")) and not (c_sba.has_meta("cmd_sba_declined") and bool(c_sba.get_meta("cmd_sba_declined"))):
				if p_c != local_player_id:
					zone_manager.move_to_command_zone(c_sba)
				elif not has_meta("_cmd_sba_pending") and hud_manager and hud_manager.has_method("open_choice_popup"):
					set_meta("_cmd_sba_pending", true)
					var c_ref: Node3D = c_sba as Node3D
					hud_manager.open_choice_popup(
						"COMMANDER ZONE SBA (%s)" % str(c_sba.card_data.get("name", "Commander")).to_upper(),
						["Move to Command Zone", "Leave in %s" % z_name_c],
						func(c_idx: int):
							remove_meta("_cmd_sba_pending")
							if not is_instance_valid(c_ref): return
							if c_idx == 0:
								zone_manager.move_to_command_zone(c_ref)
							else:
								c_ref.set_meta("cmd_sba_declined", true)
							sync_network_state()
					)
					break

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
			if (player_life[pid] <= 0 or lost_by_cmd or lost_by_poison or lost_by_deck) and can_player_lose(pid):
				if hud_manager.life_labels.has(pid):
					hud_manager.life_labels[pid].text = "DEAD"
				if not is_player_eliminated(pid):
					_eliminate_player(pid)

	# CR 704.5v (0-defense Battles), CR 704.5s (Saga final-chapter sacrifice), CR 704.5y (Role uniqueness)
	for perm_sba in battlefield_non_lands.duplicate():
		if not is_instance_valid(perm_sba) or not perm_sba.is_on_battlefield: continue
		var tl_sba := MagicRules.get_card_type_line(perm_sba.card_data).to_lower()
		if "battle" in tl_sba and perm_sba.has_method("get_named_counter"):
			if "siege" in tl_sba:
				var b_ctrl_chk: int = get_card_controller_id(perm_sba)
				var prot_id: int = int(perm_sba.get_meta("battle_protector_id")) if perm_sba.has_meta("battle_protector_id") else -1
				if prot_id <= 0 or prot_id == b_ctrl_chk or is_player_eliminated(prot_id):
					var new_prot := -1
					for op in [1, 2, 3, 4]:
						if op != b_ctrl_chk and not is_player_eliminated(op):
							new_prot = op
							break
					if new_prot > 0:
						perm_sba.set_meta("battle_protector_id", new_prot)
					else:
						zone_manager.move_to_graveyard(perm_sba)
						continue
			if perm_sba.get_named_counter("defense") <= 0 and int(MagicRules.get_card_attribute(perm_sba.card_data, "defense", "0").to_int()) > 0:
				RulesReplacementAndStatic.snapshot_lki(perm_sba, self)
				var b_ctrl := get_card_owner_id(perm_sba)
				if perm_sba.has_meta("battle_protector_id"):
					perm_sba.remove_meta("battle_protector_id")
				if MagicRules.has_multiple_faces(perm_sba.card_data):
					zone_manager.move_to_exile(perm_sba)
					if perm_sba.has_method("set_active_face"): perm_sba.set_active_face(1)
					perm_sba.set_meta("owner_player_id", b_ctrl)
					perm_sba.set_meta("cast_without_paying_mana_cost", true)
					exile_stack.erase(perm_sba)
					zone_manager.move_to_stack(perm_sba)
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
		set_meta("last_combat_damage_amount", amount)
		set_meta("last_combat_damage_player_id", int(target))
		if initiative_player_id > 0 and int(target) == initiative_player_id:
			var atk_ctrl: int = get_card_controller_id(source)
			if atk_ctrl > 0 and atk_ctrl != initiative_player_id:
				set_initiative(atk_ctrl)
		check_and_queue_triggers("COMBAT_DAMAGE_PLAYER", source, int(target), amount)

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

func roll_to_visit_attractions(pid: int) -> int:
	var has_attr := false
	for p in battlefield_non_lands:
		if is_instance_valid(p) and p.is_on_battlefield and get_card_controller_id(p) == pid and MagicRules.is_attraction(p.card_data):
			has_attr = true
			break
	if not has_attr: return 0
	var roll_val: int = roll_3d_die_for_player(pid, 6, "Visit Attractions")
	if hud_manager and hud_manager.has_method("show_toast"):
		hud_manager.show_toast("P%d (%s) rolled %d to Visit Attractions!" % [pid, get_player_display_name(pid), roll_val], Color(0.96, 0.78, 0.36, 1.0))
	check_and_queue_triggers("VISIT", null, pid, roll_val)
	return roll_val

func advance_sagas_for_player(pid: int) -> void:
	for perm in battlefield_non_lands.duplicate():
		if not is_instance_valid(perm) or not perm.is_on_battlefield: continue
		if get_card_owner_id(perm) != pid: continue
		if not MagicRules.is_saga(perm.card_data): continue
		if perm.has_method("modify_named_counter"):
			perm.modify_named_counter("lore", 1)
		var cur_lore: int = perm.get_named_counter("lore") if perm.has_method("get_named_counter") else 1
		_trigger_saga_chapters(perm, cur_lore)

func check_and_queue_triggers(event_name: String, source_card: Node3D = null, event_player_id: int = -1, amount_val: int = 0) -> void:
	if turn_manager and turn_manager.turn_number != _trigger_last_turn:
		_trigger_last_turn = turn_manager.turn_number
		_trigger_fire_counts_this_turn.clear()
	if event_name == "ETB":
		set_meta("trigger_event_amount", maxi(1, amount_val))
	var all_permanents := battlefield_lands + battlefield_non_lands
	var src_valid := source_card != null and is_instance_valid(source_card)
	if (event_name == "LEAVES" or event_name == "DIE") and src_valid and not (source_card in all_permanents):
		all_permanents.append(source_card)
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
					var is_generic_etb: bool = ("a creature" in event_raw or "an artifact" in event_raw or "a land" in event_raw or "a permanent" in event_raw or "an enchantment" in event_raw or "a planeswalker" in event_raw or "another " in event_raw or "one or more " in event_raw or "creature you" in event_raw or "creatures you" in event_raw or "land you" in event_raw or "lands you" in event_raw or "permanent you" in event_raw or "permanents you" in event_raw or "artifact you" in event_raw or "artifacts you" in event_raw or "enchantment you" in event_raw or "enchantments you" in event_raw or "token" in event_raw or "enters under your control" in event_raw or "enters an opponent" in event_raw or ("you control" in event_raw and ("enters" in event_raw or "enter" in event_raw)))
					if not is_generic_etb: continue
					if "you control" in event_raw and src_owner != perm_owner: continue
					if "an opponent controls" in event_raw and src_owner == perm_owner: continue
					if not MagicRules.matches_event_type_filter(event_raw, source_card): continue
					matched = true
					var eff_etb_l := str(trig.get("effect_raw", "")).to_lower()
					if "it connives" in eff_etb_l or "have it connive" in eff_etb_l:
						def_tgt = source_card
					elif not ("target" in eff_etb_l) and (eff_etb_l.begins_with("it ") or " it " in eff_etb_l or " it." in eff_etb_l or " it," in eff_etb_l or "that creature" in eff_etb_l or "that permanent" in eff_etb_l or "that artifact" in eff_etb_l or "that enchantment" in eff_etb_l or "that land" in eff_etb_l):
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
				if "is tapped" in eff_ds and not ("is untapped" in eff_ds) and not bool(perm.is_tapped): continue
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
			elif event_name == "BECOMES_UNTAPPED" and src_valid and "becomes untapped" in event_raw:
				var eq_match_u: bool = ("equipped creature" in event_raw or "enchanted creature" in event_raw) and ("attached_to" in perm and perm.attached_to == source_card)
				var self_match_u: bool = ("this " in event_raw or "~" in event_raw or perm_name in event_raw) and perm == source_card
				var ctrl_match_u: bool = ("creature you control" in event_raw and src_owner == perm_owner and "creature" in src_type)
				if eq_match_u or self_match_u or ctrl_match_u:
					matched = true
			elif (event_name == "ATTACK" and src_valid and "attacks" in event_raw) or (event_name == "BLOCK" and src_valid and "blocks" in event_raw):
				var is_ctrl_trigger: bool = ("creature you control" in event_raw and src_owner == perm_owner)
				if perm == source_card or is_ctrl_trigger:
					var eff_l: String = str(trig.get("effect_raw", "")).to_lower()
					def_tgt = source_card if (not ("target" in eff_l)) else null
					matched = true
			elif event_name == "COMBAT_DAMAGE_PLAYER" and src_valid and "combat damage" in event_raw and "player" in event_raw:
				var is_att_cd: bool = ("enchanted creature" in event_raw or "equipped creature" in event_raw) and ("attached_to" in perm and perm.attached_to == source_card)
				if perm == source_card or is_att_cd or ("creature you control deals combat damage" in event_raw and src_owner == perm_owner):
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
					if not MagicRules.matches_cast_spell_filter(event_raw, source_card, perm): continue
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
			elif event_name == "VISIT" and (str(trig.get("condition_type", "")) == "VISIT" or event_raw == "visit"):
				var v_pid: int = event_player_id if event_player_id > 0 else turn_manager.active_player_id
				if perm_owner == v_pid:
					var lights: Array = perm.card_data.get("attraction_lights", [])
					if lights.is_empty() or (amount_val in lights):
						matched = true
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
			if matched and " while " in event_raw:
				var wh_pos := event_raw.find(" while ")
				var wh_cond := event_raw.substr(wh_pos + 7).strip_edges()
				if not wh_cond.is_empty() and not AbilityResolver.evaluate_condition(wh_cond, perm, self, perm_owner):
					matched = false

			if matched:
				if event_name == "ETB" and src_valid and is_etb_trigger_suppressed(source_card, perm_owner):
					continue
				if event_name == "DIE" and src_valid and is_die_trigger_suppressed(source_card):
					continue
				var t_key := "%d|%s" % [perm.get_instance_id(), event_name]
				var t_cnt := int(_trigger_fire_counts_this_turn.get(t_key, 0))
				var trig_eff_l := str(trig.get("effect_raw", "")).to_lower()
				var max_per_turn := 1 if ("only once each turn" in event_raw or "only once each turn" in trig_eff_l) else 16
				if t_cnt >= max_per_turn:
					continue
				var mult := 1 if max_per_turn == 1 else get_trigger_multiplier(perm, perm_owner, event_name, source_card)
				_trigger_fire_counts_this_turn[t_key] = t_cnt + 1
				for _m_i in range(mult):
					collected_by_pid[perm_owner].append({"perm": perm, "trig": trig, "def_tgt": def_tgt})

	if _trigger_batch_depth > 0:
		for pid_b in [1, 2, 3, 4]:
			var arr_b: Array = collected_by_pid.get(pid_b, [])
			if not arr_b.is_empty():
				(_trigger_batch_collected[pid_b] as Array).append_array(arr_b)
		return
	_flush_collected_triggers_apnap(collected_by_pid)

var _trigger_batch_depth: int = 0
var _trigger_batch_collected: Dictionary = {1: [], 2: [], 3: [], 4: []}

func begin_trigger_batch() -> void:
	if _trigger_batch_depth == 0:
		_trigger_batch_collected = {1: [], 2: [], 3: [], 4: []}
	_trigger_batch_depth += 1

func flush_trigger_batch() -> void:
	if _trigger_batch_depth <= 0:
		return
	_trigger_batch_depth -= 1
	if _trigger_batch_depth > 0:
		return
	var batch_copy: Dictionary = {1: (_trigger_batch_collected[1] as Array).duplicate(), 2: (_trigger_batch_collected[2] as Array).duplicate(), 3: (_trigger_batch_collected[3] as Array).duplicate(), 4: (_trigger_batch_collected[4] as Array).duplicate()}
	_trigger_batch_collected = {1: [], 2: [], 3: [], 4: []}
	_flush_collected_triggers_apnap(batch_copy)

func _flush_collected_triggers_apnap(collected_by_pid: Dictionary) -> void:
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
	_push_apnap_triggers_sequentially(apnap_order, collected_by_pid, 0)

func _push_apnap_triggers_sequentially(apnap_order: Array[int], collected_by_pid: Dictionary, p_idx: int) -> void:
	if p_idx >= apnap_order.size():
		return
	var pid: int = apnap_order[p_idx]
	var arr: Array = collected_by_pid.get(pid, [])
	if arr.is_empty():
		_push_apnap_triggers_sequentially(apnap_order, collected_by_pid, p_idx + 1)
		return
	if pid == local_player_id and arr.size() >= 2 and DisplayServer.get_name() != "headless" and hud_manager and hud_manager.has_method("open_trigger_order_popup"):
		hud_manager.open_trigger_order_popup(arr, func(ordered_arr: Array):
			_push_player_triggers_sequentially(ordered_arr, 0, func():
				_push_apnap_triggers_sequentially(apnap_order, collected_by_pid, p_idx + 1)
			)
		)
	else:
		_push_player_triggers_sequentially(arr, 0, func():
			_push_apnap_triggers_sequentially(apnap_order, collected_by_pid, p_idx + 1)
		)

func _push_player_triggers_sequentially(items: Array, idx: int, on_done: Callable) -> void:
	if idx >= items.size():
		if on_done.is_valid(): on_done.call()
		return
	var item: Dictionary = items[idx]
	var perm_v: Variant = item.get("perm", null)
	if not (perm_v is Node3D and is_instance_valid(perm_v)):
		_push_player_triggers_sequentially(items, idx + 1, on_done)
		return
	_push_ability_to_stack(perm_v as Node3D, item["trig"], "Triggered", item["def_tgt"], func():
		_push_player_triggers_sequentially(items, idx + 1, on_done)
	)

func _push_ability_to_stack(source_card: Node3D, ability_data: Dictionary, ability_type: String, default_target: Variant = null, on_pushed: Callable = Callable()) -> void:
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
			if on_pushed.is_valid(): on_pushed.call()
			return
		if ctrl_id == local_player_id:
			hud_manager.start_generic_targeting("SELECT TARGET (%s) — %s" % [req.to_upper() if not req.is_empty() else "ANY", str(source_card.card_data.get("name", "Card"))], func(chosen_target):
				_finalize_push_ability_to_stack(source_card, ability_data, ability_type, chosen_target)
				if on_pushed.is_valid(): on_pushed.call()
			, req, source_card, effect_raw)
			return
		elif ai_controller:
			var ai_tgt = ai_controller.pick_ai_target(ctrl_id, req if not req.is_empty() else eff_l)
			if ai_tgt == null and req_cnt > 0:
				if on_pushed.is_valid(): on_pushed.call()
				return
			_finalize_push_ability_to_stack(source_card, ability_data, ability_type, ai_tgt)
			if on_pushed.is_valid(): on_pushed.call()
			return
	_finalize_push_ability_to_stack(source_card, ability_data, ability_type, default_target)
	if on_pushed.is_valid(): on_pushed.call()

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
	if stack_obj.controller_id != local_player_id and turn_manager and turn_manager.has_method("break_yield_on_threat"):
		var tgt_me: bool = (stack_obj.target_ref is int and int(stack_obj.target_ref) == local_player_id) or (stack_obj.target_ref is Node3D and is_instance_valid(stack_obj.target_ref) and get_card_controller_id(stack_obj.target_ref as Node3D) == local_player_id)
		turn_manager.break_yield_on_threat("Targeted by opponent!" if tgt_me else "Opponent added to the stack")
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
			var pos_reqs: Array = card_node.get_meta("target_requirements") if card_node.has_meta("target_requirements") and card_node.get_meta("target_requirements") is Array else []
			for t_idx in range(chosen_target.size()):
				var t_cand = chosen_target[t_idx]
				var req_i: String = str(pos_reqs[t_idx]) if t_idx < pos_reqs.size() else target_req
				if t_cand is Node3D and is_instance_valid(t_cand):
					if MagicRules.is_legal_target(t_cand, req_i, caster_pid, card_node):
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

		var copy_spec: Dictionary = _parse_etb_copy_spec(oracle_text.to_lower())
		if not copy_spec.is_empty():
			var etb_owner_c: int = get_card_owner_id(card_node)
			var copy_cands: Array[Node3D] = []
			for cand_p in battlefield_non_lands + battlefield_lands:
				if not is_instance_valid(cand_p) or cand_p == card_node: continue
				if MagicRules.matches_permanent_filter(cand_p, str(copy_spec.get("filter_req", "creature")), etb_owner_c, card_node):
					copy_cands.append(cand_p)
			if not copy_cands.is_empty():
				if etb_owner_c != local_player_id or DisplayServer.get_name() == "headless" or has_meta("is_soak_test") or hud_manager == null or not hud_manager.has_method("open_choice_popup"):
					var best_c: Node3D = copy_cands[0]
					var best_score: float = -1.0
					for cp in copy_cands:
						var sc_v: float = float(cp.card_data.get("cmc", 0.0)) + (float(cp.get("dynamic_power")) if "dynamic_power" in cp else 0.0) * 0.5
						if sc_v > best_score:
							best_score = sc_v
							best_c = cp
					_apply_etb_copy_target(card_node, best_c, copy_spec)
					_finish_permanent_etb_resolution(card_node, face_idx)
					return
				else:
					var c_opts: Array[String] = []
					for cp in copy_cands:
						var cp_name := str(cp.card_data.get("name", "Permanent"))
						var cp_ctrl := get_card_controller_id(cp)
						var cp_who := "You" if cp_ctrl == etb_owner_c else ("P%d" % cp_ctrl)
						if MagicRules.is_creature(cp.card_data, 0, cp):
							c_opts.append("%s (%d/%d — %s)" % [cp_name, int(cp.dynamic_power), int(cp.dynamic_toughness), cp_who])
						else:
							c_opts.append("%s (%s)" % [cp_name, cp_who])
					if bool(copy_spec.get("is_optional", true)):
						c_opts.append("Do Not Copy (Enter Normally)")
					var c_host := card_node
					hud_manager.open_choice_popup("CHOOSE COPY — %s" % str(card_node.card_data.get("name", "Clone")).to_upper(), c_opts, func(c_idx: int):
						if not is_instance_valid(c_host): return
						if c_idx >= 0 and c_idx < copy_cands.size():
							_apply_etb_copy_target(c_host, copy_cands[c_idx], copy_spec)
						_finish_permanent_etb_resolution(c_host, face_idx)
					)
					return
		_finish_permanent_etb_resolution(card_node, face_idx)
		return
	EventBus.play_sfx("resolve")
	sync_network_state()
	event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": card_node.card_data.get("name", "")})
	run_state_based_actions()

func _parse_etb_copy_spec(face_lower: String) -> Dictionary:
	var marker := ""
	for m_cand in ["enters the battlefield as a copy of ", "enter the battlefield as a copy of ", "enters as a copy of ", "enter as a copy of "]:
		if m_cand in face_lower:
			marker = m_cand
			break
	if marker.is_empty():
		return {}
	var pos := face_lower.find(marker) + marker.length()
	var rest := face_lower.substr(pos).strip_edges()
	var filter_raw := rest
	var except_str := ""
	var exc_idx := rest.find(", except ")
	var dot_idx := rest.find(".")
	if exc_idx != -1 and (dot_idx == -1 or exc_idx < dot_idx):
		filter_raw = rest.substr(0, exc_idx).strip_edges()
		except_str = rest.substr(exc_idx + 9).strip_edges()
		if "." in except_str:
			except_str = except_str.substr(0, except_str.find(".")).strip_edges()
	elif dot_idx != -1:
		filter_raw = rest.substr(0, dot_idx).strip_edges()
	for art_p in ["any ", "an ", "a "]:
		if filter_raw.begins_with(art_p):
			filter_raw = filter_raw.substr(art_p.length()).strip_edges()
			break
	filter_raw = filter_raw.replace(" on the battlefield", "").strip_edges()
	if filter_raw.is_empty():
		filter_raw = "creature"
	var extra_kws: Array[String] = []
	for kw in ["flying", "haste", "trample", "vigilance", "deathtouch", "lifelink", "first strike", "double strike", "menace", "reach", "hexproof", "indestructible"]:
		if ("has " + kw) in except_str or ("gains " + kw) in except_str:
			extra_kws.append(kw)
	var extra_types := ""
	var et_rx := MagicRules.rx("is (?:an? )?([a-z]+) in addition to its other types")
	var et_m := et_rx.search(except_str)
	if et_m:
		extra_types = et_m.get_string(1).capitalize()
	var non_leg := ("isn't legendary" in except_str or "not legendary" in except_str)
	return {
		"filter_req": filter_raw,
		"is_optional": ("you may" in face_lower),
		"nonlegendary": non_leg,
		"extra_types": extra_types,
		"extra_keywords": extra_kws
	}

func _apply_etb_copy_target(card_node: Node3D, chosen_perm: Node3D, spec: Dictionary) -> void:
	if not is_instance_valid(card_node) or not is_instance_valid(chosen_perm): return
	card_node.set_meta("copy_of_card_data", chosen_perm.card_data.duplicate(true))
	if bool(spec.get("nonlegendary", false)):
		card_node.set_meta("copy_except_nonlegendary", true)
	var ext_t := str(spec.get("extra_types", ""))
	if not ext_t.is_empty():
		card_node.set_meta("copy_except_extra_types", ext_t)
	var ext_kws: Array = spec.get("extra_keywords", [])
	if not ext_kws.is_empty():
		card_node.set_meta("copy_except_extra_keywords", ext_kws)
	ContinuousEffectsEngine._apply_layer_1_copies([card_node])
	if card_node.has_method("refresh_visual_status"):
		card_node.refresh_visual_status()

func _finish_permanent_etb_resolution(card_node: Node3D, face_idx: int) -> void:
	if not is_instance_valid(card_node): return
	var type_line := MagicRules.get_card_type_line(card_node.card_data, face_idx).to_lower()
	var oracle_text: String = str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_idx))
	if true:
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
		if MagicRules.is_battle(card_node.card_data, face_idx) and card_node.has_method("modify_named_counter"):
			var start_def: int = str(MagicRules.get_card_attribute(card_node.card_data, "defense", "0", face_idx)).to_int()
			if start_def > 0:
				card_node.modify_named_counter("defense", start_def)
			if MagicRules.is_siege(card_node.card_data, face_idx):
				var opps_b: Array[int] = []
				for op_b in [1, 2, 3, 4]:
					if op_b != etb_owner and not is_player_eliminated(op_b):
						opps_b.append(op_b)
				if not opps_b.is_empty():
					card_node.set_meta("battle_protector_id", opps_b[0])
					if opps_b.size() >= 2 and etb_owner == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
						var prot_opts: Array[String] = []
						for op_b in opps_b:
							prot_opts.append(get_player_display_name(op_b))
						var b_ref := card_node
						hud_manager.open_choice_popup("CHOOSE PROTECTOR — %s" % str(card_node.card_data.get("name", "Siege")).to_upper(), prot_opts, func(p_idx: int):
							if is_instance_valid(b_ref) and p_idx >= 0 and p_idx < opps_b.size():
								b_ref.set_meta("battle_protector_id", opps_b[p_idx])
						)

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
	EventBus.play_sfx("reorder")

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

func get_trigger_multiplier(perm: Node3D, perm_owner: int, event_name: String, source_card: Node3D = null) -> int:
	var mult := 1
	var src_valid := source_card != null and is_instance_valid(source_card)
	var src_tl := MagicRules.get_effective_type_line(source_card.card_data, 0, source_card).to_lower() if src_valid else ""
	var src_is_creat := MagicRules.is_creature(source_card.card_data, 0, source_card) if src_valid else false
	var src_is_art := "artifact" in src_tl
	var src_is_ench := "enchantment" in src_tl
	var src_is_land := MagicRules.is_land(source_card.card_data) if src_valid else false
	var src_is_pw := MagicRules.is_planeswalker(source_card.card_data) if src_valid else false
	var src_is_ch := MagicRules.has_changeling(source_card.card_data, 0, source_card) and src_is_creat if src_valid else false
	var perm_valid := perm != null and is_instance_valid(perm)
	var perm_tl := MagicRules.get_effective_type_line(perm.card_data, 0, perm).to_lower() if perm_valid else ""
	var perm_is_creat := MagicRules.is_creature(perm.card_data, 0, perm) if perm_valid else false
	var perm_is_ch := MagicRules.has_changeling(perm.card_data, 0, perm) and perm_is_creat if perm_valid else false
	for p in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		if p.has_meta("phased_out") and bool(p.get_meta("phased_out")): continue
		if get_card_controller_id(p) != perm_owner: continue
		var ol := OracleParser.get_active_oracle_text_for_permanent(p).to_lower()
		if not ("triggers an additional time" in ol): continue
		for ln in ol.split("\n"):
			if not ("triggers an additional time" in ln): continue
			if "triggered ability of another " in ln and p == perm: continue
			if "of the chosen type" in ln:
				var chosen_t := str(p.get_meta("chosen_creature_type")).to_lower() if p.has_meta("chosen_creature_type") else ""
				if not chosen_t.is_empty() and perm_valid and (not ("creature" in ln) or perm_is_creat) and (chosen_t in perm_tl or perm_is_ch):
					mult += 1
				continue
			if "triggered ability of a legendary " in ln:
				if perm_valid and ("legendary" in perm_tl) and (not ("creature" in ln) or perm_is_creat):
					mult += 1
				continue
			if "entering" in ln:
				if event_name == "ETB" and src_valid:
					if "you control entering" in ln and get_card_controller_id(source_card) != perm_owner: continue
					var etb_ok := false
					if "legendary" in ln and "artifact" in ln:
						etb_ok = ("legendary" in src_tl) or src_is_art
					elif "permanent" in ln:
						etb_ok = true
					else:
						if src_is_creat and "creature" in ln: etb_ok = true
						if src_is_art and "artifact" in ln: etb_ok = true
						if src_is_ench and "enchantment" in ln: etb_ok = true
						if src_is_land and "land" in ln: etb_ok = true
						if src_is_pw and "planeswalker" in ln: etb_ok = true
						if not etb_ok:
							for sub_k in ["wizard", "shaman", "elf", "goblin", "zombie", "dragon", "angel", "sliver", "ally", "pirate", "knight", "soldier", "cleric", "rogue", "warrior", "merfolk", "vampire", "beast", "elemental", "human", "spirit", "cat", "bird", "snake", "dinosaur", "artificer", "druid", "monk", "assassin", "ninja", "samurai"]:
								if sub_k in ln and (sub_k in src_tl or src_is_ch):
									etb_ok = true; break
					if etb_ok: mult += 1
				continue
			if "dying" in ln or "put into a graveyard" in ln or "leaves the battlefield" in ln or "leaving the battlefield" in ln:
				if (event_name == "DIE" or event_name == "LTB") and src_valid:
					var ltb_ok := false
					if "legendary" in ln and "artifact" in ln:
						ltb_ok = ("legendary" in src_tl) or src_is_art
					elif "permanent" in ln:
						ltb_ok = true
					elif "creature" in ln and src_is_creat:
						ltb_ok = true
					elif "artifact" in ln and src_is_art:
						ltb_ok = true
					if ltb_ok: mult += 1
				continue
			if "attacking" in ln or "attacks" in ln:
				if event_name == "ATTACK" and src_valid and (src_is_creat or "permanent" in ln):
					mult += 1
				continue
			if "gaining life" in ln or "gain life" in ln:
				if event_name == "LIFE_GAIN":
					mult += 1
				continue
			if "drawing a card" in ln or "draw a card" in ln:
				if event_name == "DRAW":
					mult += 1
				continue
			if "discarding" in ln:
				if event_name == "DISCARD":
					mult += 1
				continue
			if "becomes tapped" in ln or "tapping" in ln:
				if event_name == "BECOMES_TAPPED":
					mult += 1
				continue
			if ("putting" in ln or "placed" in ln) and "counter" in ln:
				if event_name == "COUNTER_ADDED":
					mult += 1
				continue
			if ("cast" in ln or "copy" in ln) and ("instant" in ln or "sorcery" in ln or "spell" in ln):
				if (event_name == "CAST" or event_name == "SPELL_COPIED") and src_valid:
					var sp_ok := false
					if "instant or sorcery" in ln: sp_ok = ("instant" in src_tl) or ("sorcery" in src_tl)
					elif "instant" in ln: sp_ok = ("instant" in src_tl)
					elif "sorcery" in ln: sp_ok = ("sorcery" in src_tl)
					elif "noncreature" in ln: sp_ok = not ("creature" in src_tl)
					else: sp_ok = true
					if sp_ok: mult += 1
				continue
			if "triggered ability of " in ln and perm_valid:
				for sub_k2 in ["wizard", "shaman", "elf", "goblin", "zombie", "dragon", "angel", "sliver", "ally", "pirate", "knight", "soldier", "cleric", "rogue", "warrior", "merfolk", "vampire", "beast", "elemental", "human", "spirit", "cat", "bird", "snake", "dinosaur", "artificer", "druid", "monk", "assassin", "ninja", "samurai"]:
					if sub_k2 in ln and (sub_k2 in perm_tl or perm_is_ch):
						mult += 1; break
	return mult

func get_etb_trigger_multiplier(entering_card: Node3D, perm_owner: int) -> int:
	return get_trigger_multiplier(entering_card, perm_owner, "ETB", entering_card)

func is_die_trigger_suppressed(dying_card: Node3D) -> bool:
	if not is_instance_valid(dying_card): return false
	var is_creat := MagicRules.is_creature(dying_card.card_data)
	for p in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		var ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if "dying don't cause abilities to trigger" in ol and is_creat:
			return true
	return false

func get_die_trigger_multiplier(dying_card: Node3D, perm_owner: int = -1) -> int:
	var owner_chk := perm_owner if perm_owner > 0 else get_card_owner_id(dying_card)
	return get_trigger_multiplier(dying_card, owner_chk, "DIE", dying_card)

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

const KEYBINDS_PATH := "user://keybinds.json"
const KEYBIND_ORDER: Array[String] = [
	"pass_priority", "pass_turn", "auto_yield", "undo",
	"interact_card", "attack_block_card", "cycle_attacker",
	"view_graveyard", "view_exile", "view_command_zone",
	"view_log", "view_trackers", "cycle_seat_camera", "reset_camera"
]
const DEFAULT_KEYBINDS: Dictionary = {
	"pass_priority": KEY_SPACE,
	"pass_turn": KEY_P,
	"auto_yield": KEY_F6,
	"undo": KEY_Z,
	"interact_card": KEY_F,
	"attack_block_card": KEY_A,
	"cycle_attacker": KEY_TAB,
	"view_graveyard": KEY_G,
	"view_exile": KEY_E,
	"view_command_zone": KEY_C,
	"view_log": KEY_L,
	"view_trackers": KEY_K,
	"cycle_seat_camera": KEY_V,
	"reset_camera": KEY_HOME
}
const KEYBIND_LABELS: Dictionary = {
	"pass_priority": "Pass Priority / Continue",
	"pass_turn": "Pass Turn (Until End Step)",
	"auto_yield": "Toggle Auto-Yield (F6)",
	"undo": "Undo Last Action / Mana Tap",
	"interact_card": "Play / Activate Hovered Card",
	"attack_block_card": "Attack / Block / Target Hovered",
	"cycle_attacker": "Cycle Next Attacker",
	"view_graveyard": "View Graveyard",
	"view_exile": "View Exile",
	"view_command_zone": "View Command Zone",
	"view_log": "Toggle Match Event Log",
	"view_trackers": "Toggle Table Trackers",
	"cycle_seat_camera": "Cycle Seat Camera",
	"reset_camera": "Reset Camera to Your Seat"
}
var keybinds: Dictionary = {}
var _camera_cycle_pid: int = 1

func _load_keybinds() -> void:
	keybinds = DEFAULT_KEYBINDS.duplicate(true)
	if FileAccess.file_exists(KEYBINDS_PATH):
		var f := FileAccess.open(KEYBINDS_PATH, FileAccess.READ)
		if f:
			var j := JSON.new()
			if j.parse(f.get_as_text()) == OK and j.get_data() is Dictionary:
				var d: Dictionary = j.get_data()
				for act_k in DEFAULT_KEYBINDS.keys():
					if d.has(act_k) and int(d[act_k]) > 0:
						keybinds[act_k] = int(d[act_k])

func _save_keybinds() -> void:
	var f := FileAccess.open(KEYBINDS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(keybinds))

func get_keybind(action_id: String) -> int:
	return int(keybinds.get(action_id, DEFAULT_KEYBINDS.get(action_id, 0)))

func set_keybind(action_id: String, new_keycode: int) -> void:
	if not DEFAULT_KEYBINDS.has(action_id) or new_keycode <= 0 or new_keycode == KEY_ESCAPE:
		return
	var old_kc: int = get_keybind(action_id)
	for other_act in keybinds.keys():
		if other_act != action_id and int(keybinds[other_act]) == new_keycode:
			keybinds[other_act] = old_kc
	keybinds[action_id] = new_keycode
	_save_keybinds()

func reset_keybinds() -> void:
	keybinds = DEFAULT_KEYBINDS.duplicate(true)
	_save_keybinds()

func _trigger_modal_number_shortcut(num_idx: int) -> bool:
	var candidate_names := ["GenericChoiceUI", "ModalChoiceUI", "FaceChoiceUI", "ManaPopupUI", "ActivatedAbilitiesUI", "TriggerOrderUI"]
	for m_name in candidate_names:
		var modal := get_node_or_null(m_name)
		if modal and is_instance_valid(modal) and not modal.is_queued_for_deletion():
			var btns: Array[Button] = []
			_collect_visible_buttons(modal, btns)
			if num_idx >= 0 and num_idx < btns.size():
				btns[num_idx].pressed.emit()
				return true
			return false
	return false

func _collect_visible_buttons(root_n: Node, out_btns: Array[Button]) -> void:
	for ch in root_n.get_children():
		if ch is Button and (ch as Button).visible and not (ch as Button).disabled:
			out_btns.append(ch as Button)
		else:
			_collect_visible_buttons(ch, out_btns)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		_handle_joypad_button(event.button_index)
		return
	if not (event is InputEventKey and event.pressed) or event.echo: return
	var k: int = event.keycode
	var kb_ui := get_node_or_null("KeybindsUI")
	if kb_ui and is_instance_valid(kb_ui) and kb_ui.has_meta("_keybind_listening"):
		return
	var fo := get_viewport().gui_get_focus_owner()
	if fo is LineEdit or fo is TextEdit:
		if k == KEY_ESCAPE:
			fo.release_focus()
			get_viewport().set_input_as_handled()
		return

	if k == KEY_ESCAPE:
		var closed_anything: bool = handle_escape_or_backdrop_cancel()
		if not closed_anything and game_started and not mulligan_phase_active and hud_manager:
			hud_manager.toggle_settings_menu()
		get_viewport().set_input_as_handled()
		return

	if k >= KEY_1 and k <= KEY_9:
		if _trigger_modal_number_shortcut(k - KEY_1):
			get_viewport().set_input_as_handled()
			return
	if k >= KEY_KP_1 and k <= KEY_KP_9:
		if _trigger_modal_number_shortcut(k - KEY_KP_1):
			get_viewport().set_input_as_handled()
			return

	if is_decision_popup_open():
		return

	if k == get_keybind("pass_priority"):
		if hud_manager and hud_manager.phase_ui_label and turn_manager:
			turn_manager.request_primary_action()
			get_viewport().set_input_as_handled()
		return
	if k == get_keybind("pass_turn"):
		if turn_manager and turn_manager.has_method("request_pass_turn"):
			turn_manager.request_pass_turn()
			get_viewport().set_input_as_handled()
		return
	if k == get_keybind("auto_yield"):
		if turn_manager and turn_manager.has_method("toggle_yield_until_my_turn"):
			turn_manager.toggle_yield_until_my_turn()
			if hud_manager and hud_manager.has_method("show_toast"):
				hud_manager.show_toast("Auto-Yield: ON" if turn_manager.pass_until_my_turn else "Auto-Yield: OFF", Color(0.70, 0.90, 1.0, 1.0))
		get_viewport().set_input_as_handled()
		return
	if k == get_keybind("undo"):
		undo_last_action()
		get_viewport().set_input_as_handled()
		return
	if k == get_keybind("cycle_attacker"):
		if turn_manager and turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS and turn_manager.is_local_player_turn():
			combat_manager.cycle_next_attacker()
			get_viewport().set_input_as_handled()
		return
	if k == get_keybind("view_graveyard"):
		if hud_manager:
			hud_manager.open_zone_viewer("Graveyard", graveyard_stack)
			get_viewport().set_input_as_handled()
		return
	if k == get_keybind("view_exile"):
		if hud_manager:
			hud_manager.open_zone_viewer("Exile", exile_stack)
			get_viewport().set_input_as_handled()
		return
	if k == get_keybind("view_command_zone"):
		if hud_manager:
			hud_manager.open_zone_viewer("Command Zone", command_zone_cards)
			get_viewport().set_input_as_handled()
		return
	if k == get_keybind("view_log"):
		if hud_manager:
			hud_manager.toggle_match_log()
			get_viewport().set_input_as_handled()
		return
	if k == get_keybind("view_trackers"):
		if hud_manager:
			hud_manager.toggle_table_trackers()
			get_viewport().set_input_as_handled()
		return
	if k == get_keybind("cycle_seat_camera"):
		_camera_cycle_pid = (_camera_cycle_pid % 4) + 1
		move_local_camera_to_seat(_camera_cycle_pid)
		get_viewport().set_input_as_handled()
		return
	if k == get_keybind("interact_card") and hovered_card != null and is_instance_valid(hovered_card):
		var can_exile_play: bool = hovered_card.has_meta("playable_from_exile") and bool(hovered_card.get_meta("playable_from_exile"))
		if (hovered_card in hand_cards) or (hovered_card in command_zone_cards) or can_exile_play:
			_on_card_played(hovered_card)
		elif hovered_card.is_on_battlefield:
			_on_card_clicked_on_battlefield(hovered_card, MOUSE_BUTTON_LEFT)
		get_viewport().set_input_as_handled()
		return
	if k == get_keybind("attack_block_card") and hovered_card != null and is_instance_valid(hovered_card):
		if turn_manager and turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS and turn_manager.is_local_player_turn():
			combat_manager.handle_declare_attacker_key(hovered_card, event.shift_pressed)
		elif hovered_card.is_on_battlefield:
			_on_card_clicked_on_battlefield(hovered_card, MOUSE_BUTTON_LEFT)
		get_viewport().set_input_as_handled()
		return

var _mana_preview_cards: Array[Node3D] = []

func _clear_mana_preview() -> void:
	mana_system._clear_mana_preview()
func _update_mana_preview_for_card(card: Node3D) -> void:
	mana_system._update_mana_preview_for_card(card)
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
		if combat_manager.pending_attacker != null and card_node != combat_manager.pending_attacker:
			var is_pw_tgt: bool = MagicRules.is_planeswalker(card_node.card_data) and get_card_controller_id(card_node) != local_player_id
			var b_prot_id: int = int(card_node.get_meta("battle_protector_id")) if card_node.has_meta("battle_protector_id") else get_card_controller_id(card_node)
			var is_bat_tgt: bool = MagicRules.is_battle(card_node.card_data) and b_prot_id != local_player_id
			if is_pw_tgt or is_bat_tgt:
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
					var has_pw_or_bat := false
					for p_atk in battlefield_non_lands:
						if not is_instance_valid(p_atk): continue
						if MagicRules.is_planeswalker(p_atk.card_data) and get_card_controller_id(p_atk) != local_player_id:
							has_pw_or_bat = true; break
						var p_b_prot: int = int(p_atk.get_meta("battle_protector_id")) if p_atk.has_meta("battle_protector_id") else get_card_controller_id(p_atk)
						if MagicRules.is_battle(p_atk.card_data) and p_b_prot != local_player_id:
							has_pw_or_bat = true; break
					if living_opps >= 2 or has_pw_or_bat:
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
	var has_haste: bool = card_node.has_method("has_keyword") and bool(card_node.has_keyword("haste"))
	var is_sick_creature: bool = MagicRules.is_creature(card_node.card_data, card_node.active_face_index, card_node) and bool(card_node.has_summoning_sickness) and not has_haste
	var usable_mana_abilities: Array[Dictionary] = []
	for mab in mana_abilities:
		if is_sick_creature and bool(mab.get("requires_tap", true)):
			continue
		usable_mana_abilities.append(mab)
	if not usable_mana_abilities.is_empty() and not card_node.is_tapped and not has_extra_act:
		if usable_mana_abilities.size() == 1:
			var ab: Dictionary = usable_mana_abilities[0]
			var cols: Array = ab.get("colors", [])
			var combo: Array = ab.get("fixed_combo", [])
			var is_simple: bool = (cols.size() == 1 or not combo.is_empty() or bool(ab.get("dynamic_each_color", false))) and int(ab.get("life_cost", 0)) == 0 and str(ab.get("mana_cost", "")).is_empty() and not bool(ab.get("sac_cost", false)) and str(ab.get("restriction", "")).is_empty()
			if is_simple:
				add_mana_from_ability(card_node, ab, str(cols[0]) if not cols.is_empty() else "")
				return
		hud_manager.show_mana_ability_popup(card_node, usable_mana_abilities)
	elif not mana_abilities.is_empty() and usable_mana_abilities.is_empty() and not has_extra_act:
		if hud_manager and hud_manager.has_method("show_toast"):
			hud_manager.show_toast("Summoning sickness: cannot tap creature for mana.", Color(0.95, 0.72, 0.35, 1.0))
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
	return mana_system._does_mana_match_context(restriction, chosen_type, spell_context)
func get_bonus_mana_for_tap(card_node: Node3D, base_cols: Array, tapper_id: int) -> Array[String]:
	return mana_system.get_bonus_mana_for_tap(card_node, base_cols, tapper_id)
func add_mana_from_ability(card_node: Node3D, ab: Dictionary, chosen_color: String = "") -> void:
	mana_system.add_mana_from_ability(card_node, ab, chosen_color)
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
		var col_defs := [
			{"code": "W", "name": "white", "label": "White (W)"},
			{"code": "U", "name": "blue", "label": "Blue (U)"},
			{"code": "B", "name": "black", "label": "Black (B)"},
			{"code": "R", "name": "red", "label": "Red (R)"},
			{"code": "G", "name": "green", "label": "Green (G)"},
		]
		var valid_labels: Array[String] = []
		var valid_codes: Array[String] = []
		for cd in col_defs:
			if ("other than " + str(cd["name"])) in oracle_lower:
				continue
			valid_labels.append(str(cd["label"]))
			valid_codes.append(str(cd["code"]))
		if owner_id == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
			hud_manager.open_choice_popup("CHOOSE A COLOR (%s)" % str(card_node.card_data.get("name", "Card")).to_upper(), valid_labels, func(idx: int):
				if is_instance_valid(card_node) and idx >= 0 and idx < valid_codes.size():
					card_node.set_meta("chosen_color", valid_codes[idx])
					refresh_playable_card_glows()
			)
		elif not valid_codes.is_empty():
			card_node.set_meta("chosen_color", valid_codes[0])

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
	var owner_id_rep: int = get_card_owner_id(card_node)
	var tl_rep: String = MagicRules.get_effective_type_line(card_node.card_data, face_index, card_node).to_lower()
	for p_rep in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(p_rep) or not p_rep.is_on_battlefield: continue
		if get_card_controller_id(p_rep) != owner_id_rep: continue
		if "abilities_removed" in p_rep and bool(p_rep.abilities_removed): continue
		var rep_ol: String = OracleParser.get_active_oracle_text_for_permanent(p_rep).to_lower()
		if "untapped instead" in rep_ol:
			if ("if a gate would enter" in rep_ol or "gates you control enter" in rep_ol) and ("gate" in tl_rep):
				card_node.is_tapped = false
				return
			if ("if a land would enter" in rep_ol or "lands you control enter" in rep_ol) and ("land" in tl_rep):
				card_node.is_tapped = false
				return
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
			if not bool(card_node.card_data.get("etb_tapped", false)) and not bool(card_node.get("is_attacking")):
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

	if (card_node in command_zone_cards) and not card_node.has_meta("is_commander") and ((card_node.has_meta("is_companion") and bool(card_node.get_meta("is_companion"))) or ("parsed_abilities" in card_node and not str(card_node.parsed_abilities.get("companion_text", "")).is_empty())):
		if bool(player_companion_used.get(local_player_id, false)):
			if hud_manager and hud_manager.has_method("show_toast"):
				hud_manager.show_toast("Companion special action can only be used once per game (CR 702.139c).", Color(0.95, 0.55, 0.35, 1.0))
			return
		if turn_manager and turn_manager.can_act_sorcery_speed(local_player_id) and can_player_potentially_afford("{3}", local_player_id) and hud_manager and hud_manager.has_method("open_choice_popup"):
			hud_manager.open_choice_popup("COMPANION — %s" % str(card_node.card_data.get("name", "Companion")).to_upper(), ["Put into Hand ({3} — Special Action)", "Cancel"], func(ci_c: int):
				if ci_c == 0 and is_instance_valid(card_node):
					activate_companion_special_action(card_node, local_player_id)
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
		if not turn_manager.can_act_sorcery_speed(local_player_id) or lands_played_this_turn >= get_max_lands_per_turn(local_player_id): return
		lands_played_this_turn += 1
		land_played_this_turn = (lands_played_this_turn >= get_max_lands_per_turn(local_player_id))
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
		var pre_ac_type := str(add_cost.get("type", ""))
		var pre_ac_tgt := str(add_cost.get("target", ""))
		var pre_ac_amt := int(add_cost.get("amount", 0))
		if pre_ac_type == "sacrifice" and _get_legal_sacrifice_permanents(local_player_id, pre_ac_tgt).is_empty():
			if hud_manager and hud_manager.has_method("show_toast"):
				hud_manager.show_toast("Cannot cast %s — no %s to sacrifice" % [face_name, pre_ac_tgt if not pre_ac_tgt.is_empty() else "permanent"], Color(0.98, 0.35, 0.30, 1.0))
			return
		if pre_ac_type == "discard" and (hand_cards.size() - (1 if card_node in hand_cards else 0)) < pre_ac_amt:
			if hud_manager and hud_manager.has_method("show_toast"):
				hud_manager.show_toast("Cannot cast %s — not enough cards to discard" % face_name, Color(0.98, 0.35, 0.30, 1.0))
			return
		if pre_ac_type == "pay_life" and int(player_life.get(local_player_id, 0)) <= pre_ac_amt:
			if hud_manager and hud_manager.has_method("show_toast"):
				hud_manager.show_toast("Cannot cast %s — not enough life" % face_name, Color(0.98, 0.35, 0.30, 1.0))
			return
		var _was_in_command_zone: bool = (card_node in command_zone_cards)
		# CR 601.2a: Announce spell and place it on the stack before choices/targets/costs
		_pending_cast_card = card_node
		zone_manager.announce_spell_to_stack(card_node)

		var step_pay_and_push = func(raw_mana_cost: String, sac_node: Node3D, add_discard_amt: int, add_life_amt: int):
			if not is_instant and not (card_node.has_meta("cast_sneak") and bool(card_node.get_meta("cast_sneak"))) and not turn_manager.can_act_sorcery_speed(local_player_id, card_node):
				zone_manager.cancel_announced_spell(card_node); _pending_cast_card = null
				return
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
			final_mana_cost = ContinuousEffectsEngine.apply_trinisphere_floor(final_mana_cost, battlefield_lands, battlefield_non_lands)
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
				var cmd_tax_c := int(commander_cast_counts.get(card_node, 0)) * 2 if _was_in_command_zone else 0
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
					if not is_instant and not turn_manager.can_act_sorcery_speed(local_player_id, _self_ref):
						_self_ref.remove_meta("_alt_cost_chosen")
						zone_manager.cancel_announced_spell(_self_ref); _pending_cast_card = null
						return
					var pay_ctx := {"type_line": type_line, "is_commander": _was_in_command_zone, "is_activated": false, "is_multicolored": _self_ref.card_data.get("colors", []).size() > 1}
					if not can_pay_and_drain_cost(picked_c, local_player_id, pay_ctx):
						_self_ref.remove_meta("_alt_cost_chosen")
						zone_manager.cancel_announced_spell(_self_ref); _pending_cast_card = null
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
					if _was_in_command_zone:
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
					if _self_ref.get_meta("_cast_origin_zone", "") == "hand": _self_ref.set_meta("cast_from_hand", true)
					zone_manager.finalize_announced_spell_cast(_self_ref)
					_pending_cast_card = null
					if add_discard_amt > 0: hud_manager.open_discard_choice(add_discard_amt)
					sync_network_state()
				)
				return
			if add_life_amt > 0 and int(player_life.get(local_player_id, 0)) <= add_life_amt:
				zone_manager.cancel_announced_spell(card_node); _pending_cast_card = null
				return
			if card_node.has_method("has_keyword") and bool(card_node.has_keyword("assist")):
				for ap_id in [2, 3, 4]:
					if not is_player_eliminated(ap_id) and can_pay_and_drain_cost("{1}", ap_id):
						final_mana_cost = ContinuousEffectsEngine.apply_cost_reduction(final_mana_cost, 1)
						break
			if not can_pay_and_drain_cost(final_mana_cost, local_player_id, {"type_line": type_line, "is_commander": _was_in_command_zone, "is_activated": false, "is_multicolored": card_node.card_data.get("colors", []).size() > 1}):
				zone_manager.cancel_announced_spell(card_node); _pending_cast_card = null
				return
			card_node.set_meta("colors_spent_to_cast", last_mana_colors_spent.duplicate())
			card_node.set_meta("mana_spent_to_cast", last_mana_spent_amount)
			if last_phyrexian_life_paid > 0: card_node.set_meta("phyrexian_life_paid_count", int(last_phyrexian_life_paid / 2))
			if sac_node != null and is_instance_valid(sac_node):
				zone_manager.move_to_graveyard(sac_node)
			if add_life_amt > 0:
				modify_life(local_player_id, -add_life_amt)
			if _was_in_command_zone:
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
			if card_node.get_meta("_cast_origin_zone", "") == "hand":
				card_node.set_meta("cast_from_hand", true)
			zone_manager.finalize_announced_spell_cast(card_node)
			_pending_cast_card = null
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
				var div_spec: Dictionary = OracleParser.extract_division_spec(effect_scope_lower) if not is_aura_spell else {}
				if not div_spec.is_empty():
					var total_div: int = int(card_node.get_meta("chosen_x")) if bool(div_spec.get("is_x", false)) else int(div_spec.get("amount", 1))
					var max_div_tgts: int = mini(int(div_spec.get("max_targets", 3)), maxi(1, total_div))
					var picked_div_tgts: Array = []
					var pick_next_div_tgt := [Callable()]
					var finish_div_tgts := func():
						if picked_div_tgts.is_empty():
							zone_manager.cancel_announced_spell(card_node); _pending_cast_card = null; return
						card_node.set_meta("chosen_target", picked_div_tgts)
						card_node.set_meta("target_requirement", req)
						if picked_div_tgts.size() == 1:
							card_node.set_meta("target_divisions", [total_div])
							step_pay_and_push.call(final_mana_cost, sac_node, add_discard_amt, add_life_amt)
							return
						var div_allocs: Array[int] = []
						var alloc_step := [Callable()]
						alloc_step[0] = func(a_idx: int, rem_amt: int):
							if a_idx >= picked_div_tgts.size() - 1:
								div_allocs.append(rem_amt)
								card_node.set_meta("target_divisions", div_allocs)
								step_pay_and_push.call(final_mana_cost, sac_node, add_discard_amt, add_life_amt)
								return
							var rem_tgts: int = picked_div_tgts.size() - a_idx - 1
							var max_for_this: int = maxi(1, rem_amt - rem_tgts)
							var tgt_lbl: String = describe_target_for_log(picked_div_tgts[a_idx])
							hud_manager.open_x_stepper_popup("ASSIGN TO %s (1-%d)" % [tgt_lbl.to_upper(), max_for_this], "{%d}" % rem_amt, max_for_this, func(amt_pick: int):
								var clamped_a: int = clampi(amt_pick, 1, max_for_this)
								div_allocs.append(clamped_a)
								alloc_step[0].call(a_idx + 1, rem_amt - clamped_a)
							)
						alloc_step[0].call(0, total_div)
					pick_next_div_tgt[0] = func():
						var idx_n := picked_div_tgts.size() + 1
						hud_manager.start_generic_targeting("SELECT TARGET %d/%d (%s) FOR %s" % [idx_n, max_div_tgts, req.to_upper() if not req.is_empty() else "ANY", face_name], func(ch_d):
							if ch_d != null and not (ch_d in picked_div_tgts):
								picked_div_tgts.append(ch_d)
							if picked_div_tgts.size() >= max_div_tgts:
								finish_div_tgts.call()
							else:
								hud_manager.open_choice_popup("%s — TARGETS (%d/%d)" % [face_name, picked_div_tgts.size(), max_div_tgts], ["Add Another Target", "Done (Assign %d)" % total_div], func(d_ci: int):
									if d_ci == 0: pick_next_div_tgt[0].call()
									else: finish_div_tgts.call()
								)
						, req, card_node)
					pick_next_div_tgt[0].call()
					return
				var all_reqs: Array[String] = OracleParser.extract_target_requirements(effect_scope_lower)
				if not is_aura_spell and all_reqs.size() >= 2:
					var r1_h: String = all_reqs[0]
					var r2_h: String = all_reqs[1]
					if MagicRules.count_legal_targets(r1_h, local_player_id, self, card_node) < 1 or MagicRules.count_legal_targets(r2_h, local_player_id, self, card_node) < 1:
						if hud_manager: hud_manager.show_toast("No legal targets for %s" % face_name, Color(0.98, 0.35, 0.30, 1.0))
						return
					hud_manager.start_generic_targeting("SELECT TARGET 1 (%s) FOR %s" % [r1_h.to_upper(), face_name], func(t1_h):
						hud_manager.start_generic_targeting("SELECT TARGET 2 (%s) FOR %s" % [r2_h.to_upper(), face_name], func(t2_h):
							card_node.set_meta("chosen_target", [t1_h, t2_h])
							card_node.set_meta("target_requirement", r1_h)
							card_node.set_meta("target_requirements", all_reqs)
							step_pay_and_push.call(final_mana_cost, sac_node, add_discard_amt, add_life_amt)
						, r2_h, card_node)
					, r1_h, card_node)
				else:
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
				var sac_cands := _get_legal_sacrifice_permanents(local_player_id, ac_tgt)
				if sac_cands.is_empty():
					if hud_manager and hud_manager.has_method("show_toast"):
						hud_manager.show_toast("Cannot cast %s — no %s to sacrifice" % [face_name, ac_tgt if not ac_tgt.is_empty() else "permanent"], Color(0.98, 0.35, 0.30, 1.0))
					zone_manager.cancel_announced_spell(card_node); _pending_cast_card = null
					return
				hud_manager.start_generic_targeting("SACRIFICE A %s (Additional Cost)" % ac_tgt.to_upper(), func(sac_target):
					step_targeting.call(final_mana_cost, effect_scope_lower, sac_target, 0, 0)
				, sac_req, card_node)
			elif ac_type == "discard":
				var avail_hand := hand_cards.size() - (1 if card_node in hand_cards else 0)
				if avail_hand < ac_amt:
					zone_manager.cancel_announced_spell(card_node); _pending_cast_card = null
					return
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
					var apply_conv_count := func(want_n: int):
						var rem_use := clampi(want_n, 0, max_red)
						var red_c := cur_cost
						var gen_used := 0
						for h in helpers:
							if rem_use <= 0: break
							if is_instance_valid(h) and not h.is_tapped:
								h.toggle_tap(); rem_use -= 1
								var paid_pip := false
								if has_conv:
									var h_cols: Array = h.card_data.get("colors", [])
									for hc in h_cols:
										var pip := "{%s}" % str(hc).to_upper()
										if pip in red_c:
											var p_idx := red_c.find(pip)
											red_c = red_c.substr(0, p_idx) + red_c.substr(p_idx + pip.length())
											paid_pip = true; break
								if not paid_pip: gen_used += 1
						while rem_use > 0 and not graveyard_stack.is_empty():
							zone_manager.move_to_exile(graveyard_stack.pop_back()); rem_use -= 1; gen_used += 1
						red_c = ContinuousEffectsEngine.apply_cost_reduction(red_c, gen_used)
						next_fn.call(red_c, effect_scope_lower)
					hud_manager.open_choice_popup("%s — REDUCE COST?" % kw_nm.to_upper(), ["Pay Normally (%s)" % cur_cost, "Use %s (Choose 1-%d)" % [kw_nm, max_red]], func(ri: int):
						if ri == 0:
							next_fn.call(cur_cost, effect_scope_lower)
						elif max_red == 1:
							apply_conv_count.call(1)
						else:
							hud_manager.open_x_stepper_popup("%s — HOW MANY? (MAX %d)" % [kw_nm.to_upper(), max_red], cur_cost, max_red, func(c_amt: int):
								apply_conv_count.call(c_amt)
							)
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
			var run_splice_and_teamwork := func(cur_c_st: String, cur_sc_st: String):
				var do_teamwork := func(c_tw: String, sc_tw: String):
					var tw_n_pre: int = int(parsed_face.get("kw_numbers", {}).get("teamwork", 0))
					if tw_n_pre > 0 and hud_manager and hud_manager.has_method("open_choice_popup"):
						var tw_cands: Array[Node3D] = []
						var tw_pow := 0
						for twc in battlefield_non_lands:
							if is_instance_valid(twc) and twc.is_on_battlefield and get_card_controller_id(twc) == local_player_id and MagicRules.is_creature(twc.card_data, 0, twc) and not twc.is_tapped:
								tw_cands.append(twc)
								tw_pow += maxi(0, int(twc.dynamic_power))
						if tw_pow >= tw_n_pre:
							hud_manager.open_choice_popup("TEAMWORK %d" % tw_n_pre, ["Tap Creatures (Total Power >= %d)" % tw_n_pre, "Decline"], func(twi: int):
								if twi == 0 and is_instance_valid(card_node):
									var acc_p := 0
									for tc_n in tw_cands:
										if is_instance_valid(tc_n) and not tc_n.is_tapped:
											tc_n.toggle_tap(); acc_p += maxi(0, int(tc_n.dynamic_power))
											if acc_p >= tw_n_pre: break
									card_node.set_meta("used_teamwork", true)
									zone_manager.update_battlefield_positions(true)
								step_x_cost.call(c_tw, sc_tw)
							)
							return
					step_x_cost.call(c_tw, sc_tw)
				if ("instant" in type_line or "sorcery" in type_line) and hud_manager and hud_manager.has_method("open_choice_popup"):
					for sp_hc in hand_cards:
						if not is_instance_valid(sp_hc) or sp_hc == card_node or not ("parsed_abilities" in sp_hc): continue
						var sp_c_str: String = str(sp_hc.parsed_abilities.get("kw_costs", {}).get("splice", ""))
						var sp_t_req: String = str(sp_hc.parsed_abilities.get("splice_type", ""))
						if sp_c_str.is_empty(): continue
						var sp_type_ok: bool = (sp_t_req.is_empty()) or (sp_t_req in type_line) or ("instant or sorcery" in sp_t_req and ("instant" in type_line or "sorcery" in type_line))
						var comb_sp := OracleParser.combine_mana_costs(cur_c_st, sp_c_str)
						if sp_type_ok and can_player_potentially_afford(comb_sp, local_player_id):
							var sp_name: String = str(sp_hc.card_data.get("name", "Card"))
							var sp_ol: String = str(MagicRules.get_card_attribute(sp_hc.card_data, "oracle_text", ""))
							var sp_clean_lines: Array[String] = []
							for sl in sp_ol.split("\n"):
								if not sl.to_lower().strip_edges().begins_with("splice"):
									sp_clean_lines.append(sl)
							var sp_eff_txt: String = "\n".join(sp_clean_lines)
							hud_manager.open_choice_popup("SPLICE %s (%s)?" % [sp_name.to_upper(), sp_c_str], ["Splice (+%s → %s)" % [sp_c_str, comb_sp], "Do Not Splice"], func(si: int):
								if si == 0 and is_instance_valid(card_node):
									var arr_s: Array = card_node.get_meta("spliced_oracle_texts") if card_node.has_meta("spliced_oracle_texts") else []
									arr_s.append(sp_eff_txt)
									card_node.set_meta("spliced_oracle_texts", arr_s)
									do_teamwork.call(comb_sp, cur_sc_st + "\n" + sp_eff_txt.to_lower())
								else:
									do_teamwork.call(cur_c_st, cur_sc_st)
							)
							return
				do_teamwork.call(cur_c_st, cur_sc_st)
			if single_opts.size() > 1:
				hud_manager.open_choice_popup("ADDITIONAL COST — " + face_name, single_opts, func(c_idx: int):
					var pick: Dictionary = single_meta[c_idx]
					if not str(pick["meta"]).is_empty():
						card_node.set_meta(str(pick["meta"]), true)
					run_splice_and_teamwork.call(str(pick["cost"]), effect_scope_lower)
				)
			else:
				run_splice_and_teamwork.call(base_cost, effect_scope_lower)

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
	return mana_system.get_max_available_x(mana_cost_str, payer_id)
func _collect_untapped_mana_sources(pid: int) -> Array:
	return mana_system._collect_untapped_mana_sources(pid)
func can_player_potentially_afford(mana_cost_str: String, pid: int = local_player_id, spell_context: Dictionary = {}) -> bool:
	return mana_system.can_player_potentially_afford(mana_cost_str, pid, spell_context)
func _solve_mana_payment(mana_cost_str: String, payer_id: int = local_player_id, spell_context: Dictionary = {}) -> Dictionary:
	return mana_system._solve_mana_payment(mana_cost_str, payer_id, spell_context)
func preview_auto_tap_sources(mana_cost_str: String, payer_id: int = local_player_id, spell_context: Dictionary = {}) -> Array[Node3D]:
	return mana_system.preview_auto_tap_sources(mana_cost_str, payer_id, spell_context)
func can_pay_and_drain_cost(mana_cost_str: String, payer_id: int = local_player_id, spell_context: Dictionary = {}) -> bool:
	return mana_system.can_pay_and_drain_cost(mana_cost_str, payer_id, spell_context)
func spawn_mana_produced_animation(card_node: Variant, colors: Array) -> void:
	table_visuals.spawn_mana_produced_animation(card_node, colors)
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
	if bool(token_data.get("etb_attacking", false)):
		set_creature_entering_attacking(token, owner_id_override if owner_id_override > 0 else turn_manager.active_player_id)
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
	if start_loy_tok > 0 and token.has_method("modify_named_counter"):
		var eff_sl: int = RulesReplacementAndStatic.apply_counter_replacements(token, "loyalty", start_loy_tok, self)
		if eff_sl > 0: token.modify_named_counter("loyalty", eff_sl)
	run_state_based_actions()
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
	return controller_input.is_modal_ui_open()
func _find_visible_scroll_container(root: Node) -> ScrollContainer:
	return controller_input._find_visible_scroll_container(root)
func _setup_controller_cursor() -> void:
	controller_input._setup_controller_cursor()
func _get_controller_cursor_pos() -> Vector2:
	return controller_input._get_controller_cursor_pos()
func _update_controller_cursor(delta: float) -> void:
	controller_input._update_controller_cursor(delta)
func _raycast_3d_at_screen_pos(screen_pos: Vector2) -> Object:
	return controller_input._raycast_3d_at_screen_pos(screen_pos)
func _find_card_node_from_collider(obj: Object) -> Node3D:
	return controller_input._find_card_node_from_collider(obj)
func _synthesize_mouse_left_click() -> void:
	controller_input._synthesize_mouse_left_click()
func _synthesize_mouse_left_release(pos: Vector2) -> void:
	controller_input._synthesize_mouse_left_release(pos)
func _find_visible_popup_menu(root: Node) -> PopupMenu:
	return controller_input._find_visible_popup_menu(root)
func _activate_ui_control(ctrl: Control) -> bool:
	return controller_input._activate_ui_control(ctrl)
func _handle_joypad_button(btn_idx: int) -> void:
	controller_input._handle_joypad_button(btn_idx)
func close_top_modal_or_cancel() -> bool:
	return controller_input.close_top_modal_or_cancel()

var _pending_cast_card: Node3D = null

func handle_escape_or_backdrop_cancel() -> bool:
	set_meta("_last_cancel_was_action", false)
	var closed_anything: bool = close_top_modal_or_cancel()
	var was_action: bool = has_meta("_last_cancel_was_action") and bool(get_meta("_last_cancel_was_action"))
	set_meta("_last_cancel_was_action", false)
	if closed_anything and was_action and _pending_cast_card != null and is_instance_valid(_pending_cast_card):
		zone_manager.cancel_announced_spell(_pending_cast_card)
		_pending_cast_card = null
	if was_action and mana_system and mana_system.has_method("undo_recent_mana_taps"):
		var u_cnt: int = mana_system.undo_recent_mana_taps()
		if u_cnt > 0 and hud_manager and hud_manager.has_method("show_toast"):
			hud_manager.show_toast("Cancelled — untapped %d mana source(s)" % u_cnt, Color(0.65, 0.88, 1.0, 1.0))
	return closed_anything
func is_network_multiplayer() -> bool:
	return network_manager != null and network_manager.is_network_active()

func is_human_seat(pid: int) -> bool:
	if is_network_multiplayer():
		return network_manager.is_seat_human(pid)
	return pid == local_player_id

func _decode_image_buffer(bytes: PackedByteArray) -> Image:
	return table_visuals._decode_image_buffer(bytes)
func set_player_sleeve_bytes(pid: int, raw_bytes: PackedByteArray) -> void:
	table_visuals.set_player_sleeve_bytes(pid, raw_bytes)
func set_player_playmat_bytes(pid: int, raw_bytes: PackedByteArray) -> void:
	table_visuals.set_player_playmat_bytes(pid, raw_bytes)
func play_room_entry_transition(from_canvas: CanvasLayer = null) -> void:
	table_visuals.play_room_entry_transition(from_canvas)
func move_local_camera_to_seat(pid: int) -> void:
	table_visuals.move_local_camera_to_seat(pid)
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
	_net_state_seq = maxi(_net_state_seq, _expected_net_seq) + 1
	_expected_net_seq = _net_state_seq
	var snap := GameSerializer.serialize_state(self)
	snap["state_seq"] = _net_state_seq
	snap["is_host"] = (network_manager != null and network_manager.is_hosting)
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
			table_visuals._dice_advance_signal.emit()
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
		"PLAYER_CONCEDED":
			var c_pid := int(payload.get("pid", sender_seat))
			if sender_seat == 1 or c_pid == sender_seat:
				concede_game(c_pid, true)
		"SYNC_HEARTBEAT":
			if network_manager != null and not network_manager.is_hosting:
				var hb_seq := int(payload.get("seq", 0))
				var hb_cs := int(payload.get("checksum", -1))
				if hb_seq > _expected_net_seq or (hb_cs != -1 and hb_cs != NetworkManager.compute_state_checksum(self)):
					_request_resync_throttled()
		"STATE_RESYNC":
			var incoming_seq := int(payload.get("state_seq", 0))
			var from_host := bool(payload.get("is_host", false))
			if incoming_seq > 0:
				if incoming_seq < _expected_net_seq:
					return
				if incoming_seq == _expected_net_seq and not from_host:
					return
				_expected_net_seq = incoming_seq
				_net_state_seq = maxi(_net_state_seq, incoming_seq)
			GameSerializer.restore_state(self, payload)
			if turn_manager:
				turn_manager._mark_priority_changed()
			call_deferred("resume_gameplay_after_decision")
			if hud_manager and hud_manager.has_method("update_phase_ui"):
				hud_manager.update_phase_ui()
			if network_manager != null and network_manager.is_hosting and not from_host:
				sync_network_state()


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

func activate_companion_special_action(card_node: Node3D, pid: int = local_player_id) -> bool:
	if not is_instance_valid(card_node): return false
	if bool(player_companion_used.get(pid, false)): return false
	if not turn_manager or not turn_manager.can_act_sorcery_speed(pid): return false
	if not can_pay_and_drain_cost("{3}", pid, {"is_activated": true}): return false
	player_companion_used[pid] = true
	if card_node.has_meta("is_companion"): card_node.remove_meta("is_companion")
	command_zone_cards.erase(card_node)
	player_command_zones.get(pid, []).erase(card_node)
	if pid == local_player_id:
		zone_manager.move_to_hand(card_node)
	else:
		if card_node.has_method("setup_library"): card_node.setup_library()
		var p_hand: Array = player_hands.get(pid, [])
		if not (card_node in p_hand): p_hand.append(card_node)
		var st_d: Dictionary = player_stations.get(pid, {})
		var h_cont: Node3D = st_d.get("hand_container", null)
		if h_cont and is_instance_valid(h_cont):
			card_node.reparent(h_cont, true)
		zone_manager.update_opponent_hand_positions(pid, true)
	zone_manager.update_zone_counters()
	if hud_manager and hud_manager.has_method("show_toast"):
		hud_manager.show_toast("Companion %s put into hand ({3})" % str(card_node.card_data.get("name", "Companion")), Color(0.65, 0.90, 1.0, 1.0))
	return true

func _get_legal_sacrifice_permanents(pid: int, sac_tgt: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var tgt_l := sac_tgt.to_lower().strip_edges()
	for p in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if get_card_controller_id(p) != pid: continue
		var f_i: int = int(p.get("active_face_index")) if "active_face_index" in p else 0
		var ok := false
		if tgt_l == "permanent" or tgt_l.is_empty(): ok = true
		elif tgt_l == "creature": ok = MagicRules.is_creature(p.card_data, f_i, p)
		elif tgt_l == "artifact": ok = "artifact" in MagicRules.get_card_type_line(p.card_data, f_i).to_lower()
		elif tgt_l == "land": ok = MagicRules.is_land(p.card_data, f_i)
		elif tgt_l == "enchantment": ok = "enchantment" in MagicRules.get_card_type_line(p.card_data, f_i).to_lower()
		else: ok = MagicRules.is_legal_target(p, "%s you control" % tgt_l, pid, p)
		if ok: out.append(p)
	return out

func _is_card_face_playable(card_node: Node3D, face_idx: int, is_commander_zone: bool = false) -> bool:
	if is_commander_zone and not card_node.has_meta("is_commander") and ((card_node.has_meta("is_companion") and bool(card_node.get_meta("is_companion"))) or ("parsed_abilities" in card_node and not str(card_node.parsed_abilities.get("companion_text", "")).is_empty())):
		return (not bool(player_companion_used.get(local_player_id, false))) and turn_manager != null and turn_manager.can_act_sorcery_speed(local_player_id) and can_player_potentially_afford("{3}", local_player_id, {"is_activated": true})
	var tl := MagicRules.get_card_type_line(card_node.card_data, face_idx).to_lower()
	if "land" in tl and not is_commander_zone:
		return turn_manager.can_act_sorcery_speed(local_player_id) and lands_played_this_turn < get_max_lands_per_turn(local_player_id)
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
	final_cost = ContinuousEffectsEngine.apply_trinisphere_floor(final_cost, battlefield_lands, battlefield_non_lands)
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
	var pa_ac_chk: Dictionary = card_node.parsed_abilities if ("parsed_abilities" in card_node and face_idx == 0 and not card_node.parsed_abilities.is_empty()) else OracleParser.parse_oracle_text(str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_idx)))
	var ac_chk: Dictionary = pa_ac_chk.get("additional_cost", {})
	if not ac_chk.is_empty():
		var ac_t_chk := str(ac_chk.get("type", ""))
		if ac_t_chk == "sacrifice" and _get_legal_sacrifice_permanents(local_player_id, str(ac_chk.get("target", ""))).is_empty():
			return false
		elif ac_t_chk == "discard" and (hand_cards.size() - (1 if card_node in hand_cards else 0)) < int(ac_chk.get("amount", 0)):
			return false
		elif ac_t_chk == "pay_life" and int(player_life.get(local_player_id, 0)) <= int(ac_chk.get("amount", 0)):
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

func is_table_interaction_blocked() -> bool:
	if not is_inside_tree() or not game_started:
		return true
	if hud_manager and not hud_manager.game_setup_complete:
		return true
	for menu_name in [
		"DeckSelectorUI", "MultiplayerLobbyUI", "SettingsMenuUI",
		"LoadingScreenUI", "EndGameUI", "CardZoomUI", "EventLogUI",
		"CommanderDamageUI", "GraveyardViewerUI", "ZoneViewerUI",
		"StackInspectorUI", "MulliganUI"
	]:
		var n := get_node_or_null(menu_name)
		if n and is_instance_valid(n) and not n.is_queued_for_deletion():
			if ("visible" in n) and not bool(n.visible):
				continue
			return true
	return false

func is_decision_popup_open() -> bool:
	if not is_inside_tree(): return false
	if hud_manager:
		if hud_manager.active_target_callback.is_valid(): return true
		if hud_manager.search_canvas and is_instance_valid(hud_manager.search_canvas) and not hud_manager.search_canvas.is_queued_for_deletion(): return true
	var tree := get_tree()
	if tree != null:
		for grp_n in tree.get_nodes_in_group("dismissible_popup"):
			if is_instance_valid(grp_n) and not grp_n.is_queued_for_deletion():
				if ("visible" in grp_n) and not bool(grp_n.visible): continue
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
			if ("visible" in n) and not bool(n.visible): continue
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
	table_visuals._play_physics_d20_roll_sequence(contenders)
func _play_d20_roll_sequence(rounds: Array, winner_pid: int) -> void:
	table_visuals._play_d20_roll_sequence(rounds, winner_pid)
func _can_pay_ward_cost(w_cost: String, payer_id: int) -> bool:
	return mana_system._can_pay_ward_cost(w_cost, payer_id)
func _ensure_table_edge_trim(table_mesh: MeshInstance3D) -> void:
	table_visuals._ensure_table_edge_trim(table_mesh)
func roll_3d_die_for_player(pid: int, sides: int = 20, reason: String = "") -> int:
	return table_visuals.roll_3d_die_for_player(pid, sides, reason)
func flip_3d_coin_for_player(pid: int, reason: String = "") -> bool:
	return table_visuals.flip_3d_coin_for_player(pid, reason)
func _setup_room_environment() -> void:
	table_visuals._setup_room_environment()

func try_meld_permanent(source_card: Node3D, owner_id: int) -> bool:
	if source_card == null or not is_instance_valid(source_card) or not ("card_data" in source_card):
		return false
	var parts: Array = source_card.card_data.get("all_parts", []) if source_card.card_data.get("all_parts") is Array else []
	var src_name: String = str(source_card.card_data.get("name", "")).to_lower()
	var partner_name: String = ""
	var result_name: String = ""
	for ap in parts:
		if not (ap is Dictionary): continue
		var comp: String = str(ap.get("component", ""))
		var n_str: String = str(ap.get("name", ""))
		if comp == "meld_result":
			result_name = n_str
		elif comp == "meld_part" and n_str.to_lower() != src_name:
			partner_name = n_str
	if partner_name.is_empty() or result_name.is_empty():
		return false
	var partner_node: Node3D = null
	for p in battlefield_non_lands + battlefield_lands:
		if not is_instance_valid(p) or p == source_card or not p.is_on_battlefield: continue
		if get_card_owner_id(p) == owner_id and get_card_controller_id(p) == owner_id:
			if str(p.card_data.get("name", "")).to_lower() == partner_name.to_lower():
				partner_node = p
				break
	if partner_node == null:
		return false
	var result_data: Dictionary = {}
	if deck_loader and deck_loader.has_method("_load_card_cache"):
		var c_cache: Dictionary = deck_loader._load_card_cache()
		if c_cache.has(result_name):
			result_data = (c_cache[result_name] as Dictionary).duplicate(true)
	if result_data.is_empty():
		result_data = {
			"name": result_name,
			"layout": "meld",
			"type_line": "Legendary Creature",
			"cmc": int(source_card.card_data.get("cmc", 0)) + int(partner_node.card_data.get("cmc", 0)),
			"mana_cost": "",
			"colors": source_card.card_data.get("colors", []),
			"color_identity": source_card.card_data.get("color_identity", []),
			"oracle_text": "",
			"power": "5",
			"toughness": "5",
			"image_url": str(source_card.card_data.get("image_url", ""))
		}
	zone_manager.move_to_exile(source_card)
	zone_manager.move_to_exile(partner_node)
	var meld_card: Node3D = _spawn_single_token_instance(result_data, owner_id)
	if is_instance_valid(meld_card):
		meld_card.is_token = false
		meld_card.set_meta("is_melded_card", true)
		meld_card.set_meta("meld_source_cards", [source_card, partner_node])
		if hud_manager and hud_manager.has_method("show_toast"):
			hud_manager.show_toast("Melded into %s!" % result_name, Color(0.95, 0.78, 0.35, 1.0))
		return true
	return false

func try_save_from_destruction(card_node: Node3D, allow_regeneration: bool = true) -> bool:
	if card_node == null or not is_instance_valid(card_node): return false
	if allow_regeneration and "regeneration_shields" in card_node and int(card_node.regeneration_shields) > 0:
		card_node.regeneration_shields -= 1
		if "is_tapped" in card_node and not bool(card_node.is_tapped) and card_node.has_method("toggle_tap"):
			card_node.toggle_tap()
		if "marked_damage" in card_node: card_node.marked_damage = 0
		if "has_deathtouch_damage" in card_node: card_node.has_deathtouch_damage = false
		if "is_attacking" in card_node: card_node.is_attacking = false
		if "blocking_target_card" in card_node: card_node.blocking_target_card = null
		if card_node.has_method("set_combat_status"): card_node.set_combat_status("")
		if card_node.has_method("refresh_visual_status"): card_node.refresh_visual_status()
		if hud_manager and hud_manager.has_method("show_toast"):
			hud_manager.show_toast("%s regenerated!" % str(card_node.card_data.get("name", "Creature")), Color(0.45, 0.92, 0.60, 1.0))
		return true
	if "attachments" in card_node:
		for att_u in card_node.attachments.duplicate():
			if is_instance_valid(att_u):
				var u_ol := str(MagicRules.get_card_attribute(att_u.card_data, "oracle_text", "")).to_lower()
				if "umbra armor" in u_ol or "totem armor" in u_ol:
					if "marked_damage" in card_node: card_node.marked_damage = 0
					if "has_deathtouch_damage" in card_node: card_node.has_deathtouch_damage = false
					if card_node.has_method("refresh_visual_status"): card_node.refresh_visual_status()
					_on_card_to_graveyard(att_u)
					return true
	if card_node.has_method("get_named_counter") and card_node.get_named_counter("shield") > 0:
		card_node.modify_named_counter("shield", -1)
		if "marked_damage" in card_node: card_node.marked_damage = 0
		if "has_deathtouch_damage" in card_node: card_node.has_deathtouch_damage = false
		if card_node.has_method("refresh_visual_status"): card_node.refresh_visual_status()
		return true
	return false

func is_split_second_on_stack() -> bool:
	for st in active_stack:
		if st is Node3D and is_instance_valid(st):
			if st.has_method("has_keyword") and bool(st.has_keyword("split second")):
				return true
			var ol_ss := str(MagicRules.get_card_attribute(st.card_data, "oracle_text", "")).to_lower()
			if "split second" in ol_ss:
				return true
	return false

func tempt_by_ring(pid: int) -> void:
	modify_player_counter(pid, "ring", 1)
	var my_creats: Array[Node3D] = []
	for p in battlefield_non_lands:
		if is_instance_valid(p) and p.is_on_battlefield and get_card_controller_id(p) == pid and MagicRules.is_creature(p.card_data, 0, p):
			my_creats.append(p)
	var set_ring_bearer := func(chosen_rb: Node3D):
		for prev_p in battlefield_non_lands:
			if is_instance_valid(prev_p) and get_card_controller_id(prev_p) == pid and prev_p.has_method("has_custom_status") and prev_p.has_custom_status("Ring-bearer"):
				if prev_p != chosen_rb and prev_p.has_method("toggle_custom_status"):
					prev_p.toggle_custom_status("Ring-bearer")
		if is_instance_valid(chosen_rb) and chosen_rb.has_method("has_custom_status") and not chosen_rb.has_custom_status("Ring-bearer"):
			if chosen_rb.has_method("toggle_custom_status"):
				chosen_rb.toggle_custom_status("Ring-bearer")
		ContinuousEffectsEngine.recalculate_layers(battlefield_lands, battlefield_non_lands, self)
		check_and_queue_triggers("RING_TEMPTS", chosen_rb, pid)
	if my_creats.size() == 1:
		set_ring_bearer.call(my_creats[0])
	elif my_creats.size() >= 2:
		if DisplayServer.get_name() != "headless" and pid == local_player_id and hud_manager and hud_manager.has_method("open_choice_popup"):
			var rb_opts: Array[String] = []
			for mc in my_creats:
				rb_opts.append("%s (%d/%d)" % [str(mc.card_data.get("name", "Creature")), int(mc.dynamic_power), int(mc.dynamic_toughness)])
			hud_manager.open_choice_popup("CHOOSE RING-BEARER", rb_opts, func(r_idx: int):
				if r_idx >= 0 and r_idx < my_creats.size():
					set_ring_bearer.call(my_creats[r_idx])
			)
		else:
			set_ring_bearer.call(my_creats[0])
	else:
		check_and_queue_triggers("RING_TEMPTS", null, pid)

func _run_core_sba_pass() -> bool:
	var did_act := false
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
				did_act = true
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
				did_act = true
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
				did_act = true
			if tou <= 0 or (lethal_damage and not is_indestructible):
				dead_creatures.append(card)
		if "attachments" in card and not card.attachments.is_empty():
			var card_is_creat := MagicRules.is_creature(card.card_data, 0, card)
			for att_c in card.attachments.duplicate():
				if is_instance_valid(att_c) and "equipment" in MagicRules.get_card_type_line(att_c.card_data).to_lower():
					if not card_is_creat or MagicRules.has_protection_from(card, att_c):
						zone_manager.detach_card(att_c)
						did_act = true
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
		did_act = true
	# CR 704.5k: World Rule (only newest World enchantment survives)
	var world_perms: Array[Node3D] = []
	for wp in battlefield_non_lands + battlefield_lands:
		if is_instance_valid(wp) and wp.is_on_battlefield:
			var w_tl := " " + MagicRules.get_card_type_line(wp.card_data).to_lower() + " "
			if " world " in w_tl:
				world_perms.append(wp)
	if world_perms.size() > 1:
		var newest_w: Node3D = world_perms[0]
		var max_ts: int = int(newest_w.get_meta("timestamp_id")) if newest_w.has_meta("timestamp_id") else int(newest_w.get_instance_id())
		for wp2 in world_perms:
			var ts2: int = int(wp2.get_meta("timestamp_id")) if wp2.has_meta("timestamp_id") else int(wp2.get_instance_id())
			if ts2 > max_ts:
				max_ts = ts2
				newest_w = wp2
		for wp3 in world_perms:
			if wp3 != newest_w:
				zone_manager.move_to_graveyard(wp3)
				did_act = true

	for dead in dead_creatures:
		var tl_d := MagicRules.get_card_type_line(dead.card_data).to_lower()
		if "creature" in tl_d and try_save_from_destruction(dead):
			did_act = true
			continue
		RulesReplacementAndStatic.snapshot_lki(dead, self)
		EventBus.notify_die(dead)
		check_and_queue_triggers("DIE", dead)
		zone_manager.move_to_graveyard(dead)
		did_act = true
	return did_act

func can_player_lose(pid: int) -> bool:
	var cant_lose_map: Variant = get_meta("cant_lose_until_eot") if has_meta("cant_lose_until_eot") else {}
	if cant_lose_map is Dictionary and bool(cant_lose_map.get(pid, false)):
		return false
	for p in battlefield_non_lands + battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		var p_ctrl: int = get_card_controller_id(p)
		var ol := OracleParser.get_active_oracle_text_for_permanent(p).to_lower()
		if "you can't lose the game" in ol and p_ctrl == pid:
			return false
		if "opponents can't win the game" in ol and p_ctrl != pid:
			# Doesn't stop losing, only opponents winning
			pass
	return true

func can_player_win(pid: int) -> bool:
	for p in battlefield_non_lands + battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		var p_ctrl: int = get_card_controller_id(p)
		var ol := OracleParser.get_active_oracle_text_for_permanent(p).to_lower()
		if "opponents can't win the game" in ol and p_ctrl != pid:
			return false
		if "players can't win the game" in ol:
			return false
	return true

func declare_player_wins(pid: int, reason: String = "") -> void:
	if is_player_eliminated(pid) or not can_player_win(pid):
		if hud_manager and hud_manager.has_method("show_toast"):
			hud_manager.show_toast("Win prevented by static effect!", Color(1.0, 0.72, 0.30, 1.0))
		return
	for op in [1, 2, 3, 4]:
		if op != pid and not is_player_eliminated(op) and can_player_lose(op):
			eliminated_players[op] = true
	if not game_over_shown:
		game_over_shown = true
		if ai_controller and ai_controller.has_method("record_game_outcome"):
			ai_controller.record_game_outcome(pid)
		if hud_manager and hud_manager.has_method("show_game_over_banner"):
			hud_manager.show_game_over_banner(pid)
		if hud_manager and hud_manager.has_method("show_toast") and not reason.is_empty():
			hud_manager.show_toast(reason, Color(1.0, 0.85, 0.25, 1.0))

func end_the_turn_now() -> void:
	# CR 721: Exile all spells and abilities from the stack, end combat, skip to Cleanup
	for st_i in active_stack.duplicate():
		active_stack.erase(st_i)
		if st_i is Node3D and is_instance_valid(st_i):
			zone_manager.move_to_exile(st_i)
	EventBus.notify_stack(active_stack.size())
	if combat_manager:
		combat_manager._cleanup_combat_declarations()
	if turn_manager:
		turn_manager.pass_until_end_step = false
		turn_manager.current_turn_phase = TurnManager.TurnPhase.CLEANUP
		turn_manager.invalidate_auto_pass()
		EventBus.notify_phase(TurnManager.TurnPhase.CLEANUP)
		if hud_manager and hud_manager.has_method("show_toast"):
			hud_manager.show_toast("Turn ended — stack exiled, skipping to Cleanup", Color(0.65, 0.85, 1.0, 1.0))

func set_creature_entering_attacking(card_node: Node3D, owner_id: int, source_card: Node3D = null) -> void:
	if card_node == null or not is_instance_valid(card_node): return
	card_node.is_tapped = true
	card_node.has_summoning_sickness = false
	card_node.set("is_attacking", true)
	var tgt_pid := -1
	if source_card != null and is_instance_valid(source_card) and bool(source_card.get("is_attacking")):
		tgt_pid = int(source_card.get("attacking_target_player_id"))
	if tgt_pid <= 0 or tgt_pid == owner_id or is_player_eliminated(tgt_pid):
		for op_a in [1, 2, 3, 4]:
			if op_a != owner_id and not is_player_eliminated(op_a):
				tgt_pid = op_a; break
	if tgt_pid > 0:
		card_node.set("attacking_target_player_id", tgt_pid)
		if card_node.has_method("set_combat_status"):
			card_node.set_combat_status("ATK -> %s" % get_player_display_name(tgt_pid))
	if zone_manager:
		zone_manager.update_battlefield_positions(true)

func get_max_lands_per_turn(pid: int) -> int:
	var max_l := 1
	for p in battlefield_non_lands + battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		if get_card_controller_id(p) != pid: continue
		var ol := OracleParser.get_active_oracle_text_for_permanent(p).to_lower()
		if "play any number of lands" in ol or "play any number of additional lands" in ol:
			return 999
		elif "play two additional lands" in ol:
			max_l += 2
		elif "play an additional land" in ol:
			max_l += 1
	return max_l
