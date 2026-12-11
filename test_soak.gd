extends SceneTree

# ==============================================================================
# COMMANDER AT HOME — ALL-INCLUSIVE GENERIC REGRESSION & SOAK TEST SUITE
# Run headlessly from project root:
#   godot --headless --path . --script res://test_soak.gd --log-file soak_log.txt
# ==============================================================================

var _failures: Array[String] = []
var _passes: int = 0
var _suite_passes: int = 0
var _suite_failures: int = 0
var _quiet_mode: bool = false
var _suite_start_ms: int = 0

var _OracleParser: GDScript
var _AbilityResolver: GDScript
var _MagicRules: GDScript
var _GameSerializer: GDScript
var _TurnManager: GDScript
var _CombatManager: GDScript
var _ContinuousEffectsEngine: GDScript
var _ComprehensiveRules: GDScript
var _RulesReplacementAndStatic: GDScript
var _DeckLoader: GDScript

func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		_suite_passes += 1
		if not _quiet_mode:
			print("  [PASS] %s" % label)
	else:
		_failures.append(label)
		_suite_failures += 1
		printerr("  [FAIL] %s" % label)

func _begin_suite(title: String) -> void:
	_suite_passes = 0
	_suite_failures = 0
	_suite_start_ms = Time.get_ticks_msec()
	print("\n%s" % title)

func _end_suite(name_tag: String) -> void:
	var elapsed_ms := Time.get_ticks_msec() - _suite_start_ms
	print("  -> %s: %d passed, %d failed (%d ms)" % [name_tag, _suite_passes, _suite_failures, elapsed_ms])

func _initialize() -> void:
	call_deferred("_run_suite")

func _run_suite() -> void:
	await process_frame
	print("\n====================================================================")
	print("  COMMANDER AT HOME — FULL GENERIC REGRESSION & SOAK TEST SUITE")
	print("====================================================================")

	_OracleParser = load("res://OracleParser.gd")
	_AbilityResolver = load("res://AbilityResolver.gd")
	_MagicRules = load("res://MagicRules.gd")
	_GameSerializer = load("res://GameSerializer.gd")
	_TurnManager = load("res://TurnManager.gd")
	_CombatManager = load("res://CombatManager.gd")
	_ContinuousEffectsEngine = load("res://ContinuousEffectsEngine.gd")
	_ComprehensiveRules = load("res://ComprehensiveRules.gd")
	_RulesReplacementAndStatic = load("res://RulesReplacementAndStatic.gd")
	_DeckLoader = load("res://DeckLoader.gd")

	var main_scene := load("res://Main.tscn") as PackedScene
	if main_scene == null:
		printerr("FATAL: Could not load res://Main.tscn")
		quit(1)
		return

	var main := main_scene.instantiate()
	main.set_meta("is_soak_test", true)
	root.add_child(main)
	await process_frame
	await process_frame

	var ds := main.get_node_or_null("DeckSelectorUI")
	if ds and is_instance_valid(ds):
		ds.queue_free()
	await process_frame

	var total_start_ms := Time.get_ticks_msec()
	var quick_mode := false
	var only_suite := -1
	var soak_turns := 12
	for u_arg in OS.get_cmdline_user_args():
		var a := str(u_arg).strip_edges()
		if a == "--quick":
			quick_mode = true
		elif a == "--quiet":
			_quiet_mode = true
		elif a.begins_with("--suite="):
			only_suite = a.substr(8).to_int()
		elif a.begins_with("--soak-turns="):
			soak_turns = maxi(1, a.substr(13).to_int())

	if only_suite == -1 or only_suite == 1: _suite_01_module_and_cr_audit(main)
	if only_suite == -1 or only_suite == 2: _suite_02_oracle_parser_matrix()
	if only_suite == -1 or only_suite == 3: _suite_03_mana_costs_and_playability(main)
	if only_suite == -1 or only_suite == 4: _suite_04_targeting_protection_and_fizzle(main)
	if only_suite == -1 or only_suite == 5: _suite_05_triggers_counters_and_state(main)
	if only_suite == -1 or only_suite == 6: _suite_06_combat_keywords_and_sbas(main)
	if only_suite == -1 or only_suite == 7: await _suite_07_zones_serialization_decks_and_3d(main)
	if (only_suite == -1 and not quick_mode) or only_suite == 8: await _suite_08_ai_soak_turns(main, soak_turns)
	if (only_suite == -1 and not quick_mode) or only_suite == 9: await _suite_09_cached_deck_games(main, 3, maxi(4, soak_turns - 2))
	if only_suite == -1 or only_suite == 10: _suite_10_new_features_delta(main)
	if only_suite == -1 or only_suite == 11: _suite_11_recent_mechanics_regression(main)
	if only_suite == -1 or only_suite == 12: _suite_12_32_rules_updates(main)
	if only_suite == -1 or only_suite == 13: _suite_13_cr_subsystems_and_ux(main)

	var total_ms := Time.get_ticks_msec() - total_start_ms
	print("\n====================================================================")
	print("  FINAL SUMMARY: %d PASSED, %d FAILED (%.2fs)" % [_passes, _failures.size(), float(total_ms) / 1000.0])
	if not _failures.is_empty():
		print("  FAILURES:")
		for f in _failures:
			print("    - %s" % f)
	print("====================================================================\n")
	quit(0 if _failures.is_empty() else 1)

# ------------------------------------------------------------------------------
# Shared Generic Board & Card Fixtures
# ------------------------------------------------------------------------------

func _make_card_node(main: Node, data: Dictionary, owner_id: int, on_bf: bool) -> Node3D:
	var c: Node3D = main._instantiate_card()
	c.card_data = data.duplicate(true)
	c.set_meta("owner_id", owner_id)
	main.connect_card_signals(c)
	if on_bf:
		var is_l: bool = _MagicRules.is_land(c.card_data)
		var anc: Node3D = main.player_stations[owner_id]["lands_anchor" if is_l else "non_lands_anchor"]
		anc.add_child(c)
		if c.has_method("make_active"): c.make_active(c.card_data)
		c.is_on_battlefield = true
		var loy_s: String = str(c.card_data.get("loyalty", "")).strip_edges()
		if loy_s.is_valid_int() and loy_s.to_int() > 0 and c.has_method("modify_named_counter"):
			c.modify_named_counter("loyalty", loy_s.to_int())
		var def_s: String = str(c.card_data.get("defense", "")).strip_edges()
		if def_s.is_valid_int() and def_s.to_int() > 0 and c.has_method("modify_named_counter"):
			c.modify_named_counter("defense", def_s.to_int())
		if is_l: main.battlefield_lands.append(c)
		else: main.battlefield_non_lands.append(c)
	else:
		main.add_child(c)
	return c

func _reset_board(main: Node) -> void:
	_GameSerializer._clear_all_cards(main)
	main.drawn_from_empty_library = {1: false, 2: false, 3: false, 4: false}
	main.monarch_player_id = 0
	main.initiative_player_id = 0
	main.battlefield_day_night = ""
	main.game_started = true
	main.game_over_shown = false
	main.mulligan_phase_active = false
	main.spells_cast_this_turn = 0
	main.land_played_this_turn = false
	for pid in [1, 2, 3, 4]:
		main.eliminated_players[pid] = false
		main.player_life[pid] = 40
		main.player_counters[pid] = {}
		main.player_statuses[pid] = []
		main.player_dungeons[pid] = {}
		main.player_libraries[pid] = []
		main.player_hands[pid] = []
		main.player_graveyards[pid] = []
		main.player_exile[pid] = []
		main.player_command_zones[pid] = []
	for k in main.mana_pool.keys():
		main.mana_pool[k] = 0
	main.restricted_mana.clear()
	main.eot_mana_bonuses.clear()
	main.local_player_id = 1
	main.turn_manager.turn_number = 1
	main.turn_manager.active_player_id = 1
	main.turn_manager.priority_player_id = 1
	main.turn_manager.priority_passes_count = 0
	main.turn_manager.pass_until_my_turn = false
	main.turn_manager.pass_until_end_step = false
	main.turn_manager.current_turn_phase = _TurnManager.TurnPhase.PRECOMBAT_MAIN
	if main.hud_manager:
		main.hud_manager.active_target_callback = Callable()
		if main.hud_manager.search_canvas and is_instance_valid(main.hud_manager.search_canvas):
			main.hud_manager.search_canvas.queue_free()
			main.hud_manager.search_canvas = null
	var tree_r := main.get_tree()
	if tree_r != null:
		for grp_n in tree_r.get_nodes_in_group("dismissible_popup"):
			if is_instance_valid(grp_n):
				if grp_n.get_parent(): grp_n.get_parent().remove_child(grp_n)
				grp_n.queue_free()
	for n_name in ["GenericChoiceUI", "LookAndPickUI", "ScrySurveilUI", "ModalChoiceUI", "FaceChoiceUI", "XStepperUI", "TriggerOrderUI", "ProliferateUI", "DiscardHandSizeUI", "ActivatedAbilitiesUI", "ManaPopupUI", "DeckSelectorUI", "LoadingScreenUI", "EndGameUI"]:
		var n_pop := main.get_node_or_null(n_name)
		if n_pop and is_instance_valid(n_pop):
			if n_pop.get_parent(): n_pop.get_parent().remove_child(n_pop)
			n_pop.queue_free()

func _seed_library(main: Node, pid: int, count: int) -> void:
	for i in range(count):
		var lib_c: Node3D = main._instantiate_card()
		lib_c.card_data = {"name": "Island %d" % i, "type_line": "Basic Land — Island", "oracle_text": "{T}: Add {U}.", "produced_mana": ["U"]}
		lib_c.set_meta("owner_id", pid)
		var anc: Node3D = main.library_anchor if pid == main.local_player_id else main.player_stations[pid]["library"]
		anc.add_child(lib_c)
		lib_c.setup_library()
		if pid == main.local_player_id: main.library_stack.append(lib_c)
		main.player_libraries[pid].append(lib_c)

# ------------------------------------------------------------------------------
# [1/10] Module & Architecture Integrity Audit
# ------------------------------------------------------------------------------

func _suite_01_module_and_cr_audit(main: Node) -> void:
	_begin_suite("[1/10] Module & Architecture Integrity Audit...")
	var scripts := [
		"AbilityResolver.gd", "AIController.gd", "CameraControls.gd", "Card3D.gd",
		"CardManager.gd", "CombatManager.gd", "ComprehensiveRules.gd", "ContinuousEffectsEngine.gd",
		"DeckLoader.gd", "DiceRoller3D.gd", "EventBus.gd", "GameSerializer.gd",
		"HUDManager.gd", "MagicRules.gd", "Main.gd", "NetworkManager.gd",
		"OracleParser.gd", "RoomEnvironment3D.gd", "ScryfallService.gd", "SoundManager.gd",
		"TurnManager.gd", "ZoneManager.gd"
	]
	var all_loaded := true
	for s_name in scripts:
		var scr = load("res://" + s_name)
		if scr == null:
			all_loaded = false
			_assert_true(false, "Script loads cleanly: %s" % s_name)
	_assert_true(all_loaded, "All %d core GDScript modules load without parse errors" % scripts.size())

	var managers_ok: bool = (
		main.turn_manager != null and main.combat_manager != null and main.zone_manager != null
		and main.ai_controller != null and main.network_manager != null and main.hud_manager != null
		and main.deck_loader != null and load("res://DiceRoller3D.gd") != null and load("res://RoomEnvironment3D.gd") != null
	)
	_assert_true(managers_ok, "All Main sub-managers & extracted 3D modules initialized")

	for cr_num in ["702.2", "702.16", "702.21", "702.41", "704.5j", "704.5q", "608.2b", "514.2"]:
		var entry: Dictionary = _ComprehensiveRules.lookup(cr_num)
		_assert_true(not entry.is_empty(), "ComprehensiveRules.lookup('%s') resolves" % cr_num)
	_end_suite("Suite 1")

# ------------------------------------------------------------------------------
# [2/10] Generic OracleParser & CR 702 Keyword/Cost Matrix
# ------------------------------------------------------------------------------

func _suite_02_oracle_parser_matrix() -> void:
	_begin_suite("[2/10] Generic OracleParser & CR 702 Keyword/Cost Matrix...")

	var pw: Dictionary = _OracleParser.parse_oracle_text("−1: Surveil 1.\n−3: Draw a card.\n−X: Deal X damage.")
	_assert_true(pw.get("loyalty_abilities", []).size() == 3 and str(pw["loyalty_abilities"][0].get("delta_str", "")) == "-1", "Planeswalker Unicode minus loyalty abilities normalized & parsed")

	var ichor_pa: Dictionary = _OracleParser.parse_oracle_text('Planeswalkers you control have "[0]: Proliferate." and "[-12]: Take an extra turn after this one."')
	_assert_true((ichor_pa.get("granted_loyalty_abilities", []) as Array).size() == 2 and (ichor_pa.get("loyalty_abilities", []) as Array).is_empty(), "Granted loyalty abilities separated from self loyalty abilities")

	var mana_abs: Array = _OracleParser.parse_mana_abilities({"oracle_text": "{T}: Add {U} or {B}.", "type_line": "Land"}, null)
	_assert_true(mana_abs.size() == 1 and mana_abs[0].get("colors", []).size() == 2, "Dual-color mana ability parsed")

	# Table-driven CR 702 keyword presence checks
	var kw_cases := [
		["Flying, First strike, Deathtouch, Trample, Vigilance, Lifelink, Menace", ["flying", "first strike", "deathtouch", "trample", "vigilance", "lifelink", "menace"]],
		["Devoid\nUndaunted\nUmbra armor\nDecayed\nBattle cry\nMelee\nDethrone\nTraining\nMentor\nFlanking", ["devoid", "undaunted", "umbra armor", "decayed", "battle cry", "melee", "dethrone", "training", "mentor", "flanking"]],
		["Ravenous\nLiving weapon\nFor Mirrodin!\nJob select\nEvolve\nProwess\nExtort\nAscend\nConvoke\nImprovise\nDelve\nStart your engines!\nStation", ["ravenous", "living weapon", "for mirrodin!", "job select", "evolve", "prowess", "extort", "ascend", "convoke", "improvise", "delve", "start your engines!", "station"]]
	]
	for kc in kw_cases:
		var parsed: Dictionary = _OracleParser.parse_oracle_text(str(kc[0]))
		var kws: Array = parsed.get("keywords", [])
		var missing: Array[String] = []
		for expected in kc[1]:
			if not (expected in kws):
				missing.append(str(expected))
		_assert_true(missing.is_empty(), "Parsed keyword batch (%d keywords; missing=%s)" % [(kc[1] as Array).size(), str(missing)])

	# Table-driven parameterized keyword costs & numbers
	var kw_cost_cases := [
		["Sneak {1}{U}", "sneak", "{1}{U}", true],
		["Warp {1}{W}", "warp", "{1}{W}", true],
		["Web-slinging {2}{U}", "web-slinging", "{2}{U}", true],
		["Kicker {1}{G}", "kicker_cost", "{1}{G}", false],
		["Overload {3}{R}", "overload_cost", "{3}{R}", false],
		["Dash {2}{R}", "dash_cost", "{2}{R}", false],
		["Blitz {3}{B}", "blitz_cost", "{3}{B}", false],
		["Evoke {1}{U}", "evoke_cost", "{1}{U}", false],
		["Cycling {2}", "cycling", "{2}", true]
	]
	for cc in kw_cost_cases:
		var p_d: Dictionary = _OracleParser.parse_oracle_text(str(cc[0]))
		var got: String = str(p_d.get("kw_costs", {}).get(cc[1], "")) if bool(cc[3]) else str(p_d.get(cc[1], ""))
		_assert_true(got == str(cc[2]), "cost['%s'] == '%s'" % [cc[1], cc[2]])
	var pr_d: Dictionary = _OracleParser.parse_oracle_text("Phasing\nRebound")
	_assert_true(bool(pr_d.get("has_phasing", false)) and bool(pr_d.get("has_rebound", false)), "Phasing & Rebound flags parsed")

	var kw_num_cases := [
		["Firebending 2", "firebending", 2],
		["Adapt 2", "adapt", 2],
		["Monstrosity 3", "monstrosity", 3],
		["Bushido 2", "bushido", 2],
		["Afflict 2", "afflict", 2],
		["Frenzy 1", "frenzy", 1],
		["Dredge 3", "dredge", 3],
		["Afterlife 2", "afterlife", 2]
	]
	for nc in kw_num_cases:
		var p_n: Dictionary = _OracleParser.parse_oracle_text(str(nc[0]))
		var got_n: int = int(p_n.get("kw_numbers", {}).get(nc[1], 0))
		_assert_true(got_n == int(nc[2]), "kw_numbers['%s'] == %d" % [nc[1], nc[2]])

	var alt_p: Dictionary = _OracleParser.parse_oracle_text("Ward {2}\nCrew 3\nFlashback {2}{R}\nForetell {1}{U}\nStorm\nCumulative upkeep {1}\nEcho {2}{R}\nVanishing 3\nFading 2")
	_assert_true(str(alt_p.get("ward_cost", "")) == "{2}" and int(alt_p.get("crew_cost", 0)) == 3, "Ward {2} & Crew 3 parsed")
	_assert_true(str(alt_p.get("flashback_cost", "")) == "{2}{R}" and str(alt_p.get("foretell_cost", "")) == "{1}{U}" and bool(alt_p.get("has_storm", false)), "Flashback, Foretell & Storm parsed")
	_assert_true(str(alt_p.get("cumulative_upkeep_cost", "")) == "{1}" and str(alt_p.get("echo_cost", "")) == "{2}{R}" and int(alt_p.get("vanishing_count", 0)) == 3 and int(alt_p.get("fading_count", 0)) == 2, "Cumulative Upkeep, Echo, Vanishing & Fading parsed")

	_assert_true(_OracleParser.combine_mana_costs("{1}{U}", "{2}{U}") == "{3}{U}{U}", "combine_mana_costs sums generic & merges colored")
	_assert_true(_OracleParser.multiply_mana_cost("{1}{R}", 3) == "{3}{R}{R}{R}", "multiply_mana_cost scales cost")
	_assert_true(_OracleParser.apply_overload_text("Destroy target creature.") == "Destroy each creature.", "Overload replaces target with each")
	_assert_true(_OracleParser.apply_cleave_text("Destroy target [nonland] permanent.") == "Destroy target permanent.", "Cleave strips bracketed text")
	_end_suite("Suite 2")

# ------------------------------------------------------------------------------
# [3/10] Generic Mana Solver, Cost Reduction & Playability Matrix
# ------------------------------------------------------------------------------

func _suite_03_mana_costs_and_playability(main: Node) -> void:
	_begin_suite("[3/10] Generic Mana Solver, Cost Reduction & Playability Matrix...")
	_reset_board(main)

	var isl := _make_card_node(main, {"name": "Island", "type_line": "Basic Land — Island", "oracle_text": "{T}: Add {U}."}, 1, true)
	var wastes := _make_card_node(main, {"name": "Wastes", "type_line": "Basic Land", "oracle_text": "{T}: Add {C}."}, 1, true)
	var prev_tap: Array = main.preview_auto_tap_sources("{1}", 1, {})
	_assert_true(prev_tap.size() == 1 and prev_tap[0] == wastes and not wastes.is_tapped and not isl.is_tapped, "Auto-tap preview prioritizes {C} over {U} for generic cost without mutating lands")

	var _art1 := _make_card_node(main, {"name": "Sol Ring", "type_line": "Artifact", "oracle_text": "{T}: Add {C}{C}."}, 1, true)
	var _art2 := _make_card_node(main, {"name": "Arcane Signet", "type_line": "Artifact", "oracle_text": "{T}: Add one mana of any color in your commander's color identity."}, 1, true)
	var aff_data := {"name": "Thoughtcast", "type_line": "Sorcery", "mana_cost": "{4}{U}", "oracle_text": "Affinity for artifacts\nDraw two cards."}
	var red_amt: int = _ContinuousEffectsEngine.get_cost_reduction(aff_data, 1, main.battlefield_lands, main.battlefield_non_lands)
	var final_c: String = _ContinuousEffectsEngine.apply_cost_reduction("{4}{U}", red_amt)
	_assert_true(red_amt >= 2 and final_c == "{2}{U}", "Affinity for artifacts reduced {4}{U} to %s" % final_c)

	_assert_true(not _MagicRules.is_instant_speed({"name": "Increasing Confusion", "type_line": "Sorcery", "oracle_text": "Mill X cards.\nFlashback {X}{U}"}), "Flashback Sorcery is NOT instant speed")
	_assert_true(_MagicRules.is_instant_speed({"name": "Ambush Viper", "type_line": "Creature — Snake", "oracle_text": "Flash\nDeathtouch"}), "Creature with Flash IS instant speed")

	_assert_true(_AbilityResolver._matches_library_filter({"name": "Sol Ring", "type_line": "Artifact", "cmc": 1}, "search your library for an artifact card with mana value 1 or less"), "Library filter matches CMC<=1 artifact")
	_assert_true(not _AbilityResolver._matches_library_filter({"name": "Arcane Signet", "type_line": "Artifact", "cmc": 2}, "search your library for an artifact card with mana value 1 or less"), "Library filter rejects CMC 2 artifact")

	main.eot_mana_bonuses.append({"filter": "island", "add_color": "U", "all_players": true, "owner_id": 1})
	var bonus_u: Array = main.get_bonus_mana_for_tap(isl, ["U"], 1)
	_assert_true(bonus_u.size() == 1 and bonus_u[0] == "U", "EOT mana bonus grants +1 {U} when tapping matching land")
	main.eot_mana_bonuses.clear()
	_end_suite("Suite 3")

# ------------------------------------------------------------------------------
# [4/10] Generic Targeting, Protection (DEBT), Ward & Stack Fizzle Matrix
# ------------------------------------------------------------------------------

func _suite_04_targeting_protection_and_fizzle(main: Node) -> void:
	_begin_suite("[4/10] Generic Targeting, Protection (DEBT) & Fizzle Matrix...")
	_reset_board(main)

	var red_src := _make_card_node(main, {"name": "Shock", "type_line": "Instant", "colors": ["R"], "oracle_text": "Shock deals 2 damage to any target."}, 1, false)
	var pro_red := _make_card_node(main, {"name": "Silver Knight", "type_line": "Creature — Human Knight", "colors": ["W"], "power": "2", "toughness": "2", "oracle_text": "First strike, protection from red"}, 2, true)
	var hex_c := _make_card_node(main, {"name": "Invisible Stalker", "type_line": "Creature — Human Rogue", "colors": ["U"], "power": "1", "toughness": "1", "oracle_text": "Hexproof"}, 2, true)
	var shroud_c := _make_card_node(main, {"name": "Plaxmanta", "type_line": "Creature — Beast", "colors": ["G", "U"], "power": "2", "toughness": "2", "oracle_text": "Shroud"}, 1, true)
	var devoid_src := _make_card_node(main, {"name": "Eldrazi Skyspawner", "type_line": "Creature — Eldrazi Drone", "colors": ["U"], "oracle_text": "Devoid\nFlying"}, 1, true)
	var prot_blue := _make_card_node(main, {"name": "White Knight", "type_line": "Creature — Human Knight", "oracle_text": "Protection from blue"}, 2, true)

	_assert_true(not _MagicRules.is_legal_target(pro_red, "creature", 1, red_src), "Protection from red blocks red targeting")
	_assert_true(not _MagicRules.is_legal_target(hex_c, "creature", 1, red_src), "Hexproof blocks opponent targeting")
	_assert_true(not _MagicRules.is_legal_target(shroud_c, "creature", 1, red_src), "Shroud blocks controller targeting")
	_assert_true(not _MagicRules.has_protection_from(prot_blue, devoid_src), "Devoid source bypasses color protection")

	# Multi-type comma-separated spell targeting
	var ss_req: String = _OracleParser.extract_target_requirement("Counter target enchantment, instant, or sorcery spell.")
	var inst_spell := _make_card_node(main, {"name": "Opt", "type_line": "Instant", "oracle_text": "Scry 1. Draw a card."}, 2, false)
	var art_spell := _make_card_node(main, {"name": "Sol Ring", "type_line": "Artifact", "oracle_text": "{T}: Add {C}{C}."}, 2, false)
	_assert_true(_MagicRules.is_legal_target(inst_spell, ss_req, 1, null) and not _MagicRules.is_legal_target(art_spell, ss_req, 1, null), "Comma-separated spell target filter accepts Instant and rejects Artifact")

	# Non-combat Protection damage prevention
	_AbilityResolver.execute_effect_text("Deal 3 damage to target creature.", red_src, pro_red, main, 1)
	_assert_true(int(pro_red.marked_damage) == 0, "Protection prevented non-combat damage from matching color")

	# CR 608.2b Fizzle when target leaves zone
	var art1 := _make_card_node(main, {"name": "Sol Ring", "type_line": "Artifact", "oracle_text": "{T}: Add {C}{C}."}, 1, true)
	var fizz_tgt := _make_card_node(main, {"name": "Llanowar Elves", "type_line": "Creature — Elf Druid", "power": "1", "toughness": "1"}, 2, true)
	main._finalize_push_ability_to_stack(art1, {"effect_raw": "Destroy target creature.", "target_requirement": "creature"}, "Activated", fizz_tgt)
	main.zone_manager.move_to_graveyard(fizz_tgt)
	main.resolve_top_stack_card()
	_assert_true(main.active_stack.is_empty(), "Ability fizzled cleanly when target became illegal (CR 608.2b)")
	_end_suite("Suite 4")

# ------------------------------------------------------------------------------
# [5/10] Generic Triggers, Counters, Replacements & State Trackers
# ------------------------------------------------------------------------------

func _suite_05_triggers_counters_and_state(main: Node) -> void:
	_begin_suite("[5/10] Generic Triggers, Counters, Replacements & State Trackers...")
	_reset_board(main)
	_seed_library(main, 1, 10)

	# Draw trigger
	var skulker := _make_card_node(main, {
		"name": "Chasm Skulker", "type_line": "Creature — Squid Horror", "power": "1", "toughness": "1",
		"oracle_text": "Whenever you draw a card, put a +1/+1 counter on Chasm Skulker."
	}, 1, true)
	main.zone_manager.draw_card()
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	_assert_true(int(skulker.counter_amount) == 1, "Draw trigger added +1/+1 counter")

	# Plural 'enter' ETB trigger
	var artillerist := _make_card_node(main, {
		"name": "Ingenious Artillerist", "type_line": "Creature — Human Artificer", "power": "3", "toughness": "1",
		"oracle_text": "Whenever one or more artifacts you control enter, this creature deals that much damage to each opponent."
	}, 1, true)
	var thopter := _make_card_node(main, {"name": "Thopter", "type_line": "Artifact Creature — Thopter", "power": "1", "toughness": "1", "oracle_text": "Flying"}, 1, true)
	var p2_life_before: int = int(main.player_life[2])
	main.check_and_queue_triggers("ETB", thopter)
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	_assert_true(int(main.player_life[2]) == p2_life_before - 1, "Plural 'enter' ETB trigger dealt 'that much' damage to opponent")

	# Prowess
	var prowess_c := _make_card_node(main, {"name": "Monastery Swiftspear", "type_line": "Creature — Human Monk", "power": "1", "toughness": "2", "oracle_text": "Haste\nProwess"}, 1, true)
	var opt_spell := _make_card_node(main, {"name": "Opt", "type_line": "Instant", "colors": ["U"], "oracle_text": "Scry 1. Draw a card."}, 1, false)
	main.check_and_queue_triggers("CAST", opt_spell)
	main.run_state_based_actions()
	_assert_true(int(prowess_c.dynamic_power) == 2 and int(prowess_c.dynamic_toughness) == 3, "Prowess granted +1/+1 on noncreature cast")

	# Energy + Proliferate
	_AbilityResolver.execute_effect_text("You get {E}{E}.", null, null, main, 1)
	_AbilityResolver.execute_effect_text("Proliferate.", null, null, main, 1)
	_assert_true(int(main.player_counters.get(1, {}).get("energy", 0)) == 3 and int(skulker.counter_amount) == 2, "Energy + Proliferate incremented both player energy and permanent counters")

	# Empower + Loyalty golden sheen
	_AbilityResolver.execute_effect_text("Empower Jace 3.", null, null, main, 1)
	_AbilityResolver.execute_effect_text("Empower Jace 1.", null, null, main, 1)
	var jace_tok: Node3D = null
	for p in main.battlefield_non_lands:
		if is_instance_valid(p) and "jace" in str(p.card_data.get("name", "")).to_lower():
			jace_tok = p; break
	_assert_true(jace_tok != null and jace_tok.get_named_counter("loyalty") == 4 and main._has_activatable_nonmana_ability(jace_tok), "Empower stacked loyalty to 4 and enabled loyalty activation glow")

	# Undying + Finality + Stun + Shield + CR 704.5q
	var undy := _make_card_node(main, {"name": "Strangleroot Geist", "type_line": "Creature — Spirit", "power": "2", "toughness": "1", "oracle_text": "Haste\nUndying"}, 1, true)
	main.zone_manager.move_to_graveyard(undy)
	_assert_true(undy.is_on_battlefield and int(undy.counter_amount) == 1, "Undying returned creature with +1/+1 counter")
	undy.modify_named_counter("finality", 1)
	main.zone_manager.move_to_graveyard(undy)
	_assert_true(not undy.is_on_battlefield and (undy in main.exile_stack), "Finality counter exiled creature instead of graveyard")

	skulker.toggle_tap()
	skulker.modify_named_counter("stun", 1)
	main.zone_manager.untap_single_card(skulker)
	_assert_true(skulker.is_tapped and skulker.get_named_counter("stun") == 0, "Stun counter prevented untap")

	skulker.modify_named_counter("shield", 1)
	_AbilityResolver.execute_effect_text("Destroy all creatures.", null, null, main, 2)
	_assert_true(skulker.is_on_battlefield and skulker.get_named_counter("shield") == 0, "Shield counter saved creature from Destroy")

	skulker.clear_counters()
	skulker.modify_named_counter("+1/+1", 3)
	skulker.modify_named_counter("-1/-1", 2)
	main.run_state_based_actions()
	_assert_true(skulker.get_named_counter("+1/+1") == 1 and skulker.get_named_counter("-1/-1") == 0, "CR 704.5q annihilated +1/+1 and -1/-1 counters")

	# Monarch, Initiative, Ring, Day/Night, "If you do"
	_AbilityResolver.execute_effect_text("You become the monarch.", null, null, main, 1)
	_AbilityResolver.execute_effect_text("You take the initiative.", null, null, main, 1)
	_AbilityResolver.execute_effect_text("The Ring tempts you.", null, null, main, 1)
	_AbilityResolver.execute_effect_text("It becomes Night.", null, null, main, 1)
	_assert_true(main.monarch_player_id == 1 and main.initiative_player_id == 1 and main.battlefield_day_night == "Night", "Monarch, Initiative, and Night state tracked")

	while main.hand_cards.size() > 1:
		var ex: Node3D = main.hand_cards.pop_back() as Node3D
		main._on_card_to_graveyard(ex)
	_AbilityResolver.execute_effect_text("Discard a card. If you do, draw a card.", null, null, main, 1)
	_assert_true(main.hand_cards.size() == 1, "'If you do' discard-to-draw drew replacement card")
	_end_suite("Suite 5")

# ------------------------------------------------------------------------------
# [6/10] Generic Combat Rules, Keywords, Attachments & SBAs (CR 704.5)
# ------------------------------------------------------------------------------

func _suite_06_combat_keywords_and_sbas(main: Node) -> void:
	_begin_suite("[6/10] Generic Combat Rules, Keywords, Attachments & SBAs (CR 704.5)...")
	_reset_board(main)

	var dt_trample := _make_card_node(main, {"name": "Questing Beast", "type_line": "Creature — Beast", "colors": ["G"], "power": "4", "toughness": "4", "oracle_text": "Deathtouch\nTrample\nLifelink"}, 1, true)
	dt_trample.has_summoning_sickness = false
	var blk := _make_card_node(main, {"name": "Big Wall", "type_line": "Creature — Treefolk", "colors": ["G"], "power": "0", "toughness": "8"}, 2, true)
	dt_trample.set("is_attacking", true); dt_trample.set("attacking_target_player_id", 2)
	blk.set("is_blocking", true); blk.set("blocking_target_creature", dt_trample)
	main.combat_manager._resolve_combat_damage()
	_assert_true(int(main.player_life[2]) == 37 and int(main.player_life[1]) == 44 and not blk.is_on_battlefield, "Deathtouch + Trample + Lifelink resolved lethal 1 to 0/8 blocker, 3 trample, and +4 life")

	var fs_atk := _make_card_node(main, {"name": "White Knight", "type_line": "Creature — Human Knight", "colors": ["W"], "power": "3", "toughness": "1", "oracle_text": "First strike"}, 1, true)
	var norm_blk := _make_card_node(main, {"name": "Hill Giant", "type_line": "Creature — Giant", "colors": ["R"], "power": "3", "toughness": "3"}, 2, true)
	fs_atk.set("is_attacking", true); fs_atk.set("attacking_target_player_id", 2)
	norm_blk.set("is_blocking", true); norm_blk.set("blocking_target_creature", fs_atk)
	main.combat_manager._resolve_combat_damage()
	_assert_true(fs_atk.is_on_battlefield and not norm_blk.is_on_battlefield, "First Strike killed 3/3 blocker before taking normal damage")

	# Evasion & Blocking Restrictions
	var iw_atk := _make_card_node(main, {"name": "Islandwalk Fish", "type_line": "Creature", "power": "2", "toughness": "2", "oracle_text": "Islandwalk"}, 1, true)
	var blk_c := _make_card_node(main, {"name": "Bear", "type_line": "Creature", "power": "2", "toughness": "2", "oracle_text": ""}, 2, true)
	_make_card_node(main, {"name": "Opp Island", "type_line": "Basic Land — Island", "oracle_text": "{T}: Add {U}."}, 2, true)
	_assert_true(not _CombatManager.can_creature_block(iw_atk, blk_c), "Landwalk prevents blocking when defender controls matching land")
	blk_c.parsed_abilities = _OracleParser.parse_oracle_text("Unleash")
	blk_c.modify_counters(1)
	_assert_true(not _CombatManager.can_creature_block(fs_atk, blk_c), "Unleash creature with +1/+1 counter cannot block")

	var wall := _make_card_node(main, {"name": "Wall of Omens", "type_line": "Creature — Wall", "power": "0", "toughness": "4", "oracle_text": "Defender"}, 1, true)
	wall.has_summoning_sickness = false
	main.combat_manager.handle_declare_attacker_key(wall, false)
	_assert_true(not bool(wall.get("is_attacking")), "Defender blocked from attacking (CR 702.3)")

	# Animated Land + Equipment + Marked Damage CR 514.2 Persistence -> Cleanup CR 704.5n
	var tar_pit := _make_card_node(main, {"name": "Creeping Tar Pit", "type_line": "Land", "oracle_text": "Creeping Tar Pit becomes a 3/2 blue and black Elemental creature until end of turn."}, 1, true)
	_AbilityResolver.execute_effect_text("Creeping Tar Pit becomes a 3/2 blue and black Elemental creature until end of turn.", tar_pit, null, main, 1)
	var eq := _make_card_node(main, {"name": "Test Sword", "type_line": "Artifact — Equipment", "oracle_text": "Equipped creature gets +1/+1.\nEquip {1}"}, 1, true)
	main.zone_manager.attach_card_to_creature(eq, tar_pit, false)
	tar_pit.toggle_tap()
	tar_pit.marked_damage = 2
	main.combat_manager._cleanup_combat_declarations()
	_assert_true(int(tar_pit.marked_damage) == 2 and tar_pit.is_tapped and not eq.is_tapped, "CR 514.2: marked_damage persists past End of Combat; Equipment stays untapped")

	main.turn_manager.current_turn_phase = _TurnManager.TurnPhase.END
	main.turn_manager._step_single_phase()
	main.run_state_based_actions()
	_assert_true(int(tar_pit.marked_damage) == 0 and not _MagicRules.is_creature(tar_pit.card_data, 0, tar_pit) and eq.get("attached_to") == null, "Cleanup cleared marked_damage, reverted animated land, and CR 704.5n detached Equipment")

	# Poison SBA (CR 704.5c), Mill vs Empty Draw SBA (CR 704.5b)
	var inf_c := _make_card_node(main, {"name": "Glistener Elf", "type_line": "Creature — Elf", "power": "10", "toughness": "1", "oracle_text": "Infect"}, 1, true)
	inf_c.set("is_attacking", true); inf_c.set("attacking_target_player_id", 3)
	main.combat_manager._resolve_combat_damage()
	_assert_true(int(main.player_counters.get(3, {}).get("poison", 0)) == 10 and main.is_player_eliminated(3), "10 Infect damage eliminated P3 via Poison SBA (CR 704.5c)")

	_seed_library(main, 2, 2)
	_AbilityResolver.execute_effect_text("Target opponent mills 3 cards.", null, 2, main, 1)
	_assert_true(main.player_libraries[2].is_empty() and not main.is_player_eliminated(2), "Milling empty library did not eliminate P2")

	main.local_player_id = 1
	main.library_stack.clear()
	main.zone_manager.draw_card()
	_assert_true(main.is_player_eliminated(1), "Drawing from empty library eliminated player via CR 704.5b")
	_end_suite("Suite 6")

# ------------------------------------------------------------------------------
# [7/10] Generic Zones, Serialization, Deck Validation & 3D World Audit
# ------------------------------------------------------------------------------

func _suite_07_zones_serialization_decks_and_3d(main: Node) -> void:
	_begin_suite("[7/10] Generic Zones, Serialization, Deck Validation & 3D World Audit...")
	_reset_board(main)

	var host := _make_card_node(main, {"name": "Commander Test", "type_line": "Legendary Creature — Wizard", "power": "3", "toughness": "3"}, 1, true)
	host.set_meta("is_commander", true)
	var eq := _make_card_node(main, {"name": "Swiftfoot Boots", "type_line": "Artifact — Equipment", "oracle_text": "Equipped creature has hexproof and haste.\nEquip {1}"}, 1, true)
	main.zone_manager.attach_card_to_creature(eq, host, false)
	main.modify_player_counter(1, "energy", 5)
	main.set_monarch(1)
	main.commander_damage[2] = {host: 7}

	var s_obj = main.StackObject.new()
	s_obj.name = "Test Trigger"
	s_obj.effect_text = "Draw a card."
	s_obj.controller_id = 1
	s_obj.source_card = host
	main.active_stack.append(s_obj)

	var snap: Dictionary = _GameSerializer.serialize_state(main)
	var before_orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	_GameSerializer.restore_state(main, snap)
	await process_frame
	_GameSerializer.restore_state(main, snap)
	await process_frame
	var after_orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)

	var found_att := false
	for c in main.battlefield_non_lands:
		if is_instance_valid(c) and "attachments" in c and not c.attachments.is_empty():
			found_att = true; break
	_assert_true(found_att and int(main.player_counters.get(1, {}).get("energy", 0)) == 5 and main.monarch_player_id == 1, "GameSerializer preserved attachments, energy counters, and Monarch")
	_assert_true(main.active_stack.size() == 1 and str(main.active_stack[0].get("name")) == "Test Trigger", "GameSerializer preserved StackObject items on active_stack")
	_assert_true(after_orphans <= before_orphans + 5, "GameSerializer double-restore does not leak orphan nodes (delta=%d)" % int(after_orphans - before_orphans))

	# DeckLoader Commander Legality Validator
	var sample_cards := [{"name": "Test Cmdr", "quantity": 1, "color_identity": ["U"]}]
	for i in range(98):
		sample_cards.append({"name": "Island", "quantity": 1, "color_identity": ["U"]})
	sample_cards.append({"name": "Mountain", "quantity": 1, "color_identity": ["R"]})
	var bad_val: Dictionary = _DeckLoader.validate_commander_deck({"commander": "Test Cmdr", "cards": sample_cards})
	_assert_true(not bool(bad_val.get("valid", true)), "DeckLoader flags CR 903.4 Color Identity violation")

	# All 13 Table Surfaces
	var all_surf_ok := true
	var tbl: MeshInstance3D = main.get_node_or_null("tableSurface")
	for s_id in main.TABLE_SURFACES:
		main.apply_playmat_theme(str(s_id))
		if tbl and tbl.get_surface_override_material(0) == null:
			all_surf_ok = false
	_assert_true(all_surf_ok and main.TABLE_SURFACES.size() == 13, "All 13 table surfaces generated valid PBR materials")
	_end_suite("Suite 7")

# ------------------------------------------------------------------------------
# [8/10] Multi-Mechanic 4-AI Commander Soak & Invariant Verifier
# ------------------------------------------------------------------------------

func _suite_08_ai_soak_turns(main: Node, target_turns: int) -> void:
	_begin_suite("[8/10] Running %d-Turn Multi-Mechanic 4-AI Commander Soak..." % target_turns)
	_reset_board(main)
	var card_pool := [
		{"name": "Forest", "type_line": "Basic Land — Forest", "oracle_text": "{T}: Add {G}.", "produced_mana": ["G"]},
		{"name": "Island", "type_line": "Basic Land — Island", "oracle_text": "{T}: Add {U}.", "produced_mana": ["U"]},
		{"name": "Grizzly Bears", "type_line": "Creature — Bear", "mana_cost": "{1}{G}", "cmc": 2, "power": "2", "toughness": "2", "oracle_text": ""},
		{"name": "Phantom Warrior", "type_line": "Creature — Illusion Warrior", "mana_cost": "{1}{U}{U}", "cmc": 3, "power": "2", "toughness": "2", "oracle_text": "Phantom Warrior can't be blocked."},
		{"name": "Divination", "type_line": "Sorcery", "mana_cost": "{2}{U}", "cmc": 3, "oracle_text": "Draw two cards."},
		{"name": "Aether Hub", "type_line": "Land", "oracle_text": "When Aether Hub enters the battlefield, you get {E}.\n{T}: Add {C}."}
	]
	for pid in [1, 2, 3, 4]:
		for idx in range(36):
			var c: Node3D = main._instantiate_card()
			c.card_data = card_pool[idx % card_pool.size()].duplicate(true)
			c.set_meta("owner_id", pid)
			main.connect_card_signals(c)
			var anc: Node3D = main.library_anchor if pid == 1 else main.player_stations[pid]["library"]
			anc.add_child(c)
			c.setup_library()
			if pid == 1: main.library_stack.append(c)
			main.player_libraries[pid].append(c)
		for _h in range(7):
			if pid == 1: main.zone_manager.draw_card()
			else: main.zone_manager.draw_opponent_card(pid)

	main.local_player_id = 99
	main.starting_player_id = 1
	main.mulligan_phase_active = false
	main.turn_manager.set_starting_player(1)
	main.turn_manager.advance_turn_phase(false)

	var guard := 0
	var max_steps := target_turns * 150
	while main.turn_manager.turn_number <= target_turns and guard < max_steps:
		guard += 1
		var p_id: int = main.turn_manager.priority_player_id
		if main.ai_controller and main.ai_controller.should_ai_act_on_priority(p_id):
			main.ai_controller._execute_ai_step(p_id)
		else:
			main.turn_manager.pass_priority(true)
		if guard % 15 == 0:
			await process_frame

	_assert_true(main.turn_manager.turn_number > target_turns, "Completed %d full 4-AI turns without stalling (Turn %d in %d steps)" % [target_turns, main.turn_manager.turn_number, guard])
	main.local_player_id = 1
	_end_suite("Suite 8")

# ------------------------------------------------------------------------------
# [9/10] Randomized Cached-Deck Full Game Emulation
# ------------------------------------------------------------------------------

func _suite_09_cached_deck_games(main: Node, num_games: int, turns_per_game: int) -> void:
	_begin_suite("[9/10] Emulating %d Full Games Using Random Cached Decks (%d turns each)..." % [num_games, turns_per_game])
	var cache: Dictionary = main.deck_loader._load_deck_cache()
	var keys: Array = cache.keys()
	if keys.is_empty():
		print("  [SKIP] No cached decks found in user://deck_cache.json — import decks in-game first.")
		_end_suite("Suite 9")
		return

	print("  Found %d cached deck(s) in deck library." % keys.size())
	for g_idx in range(num_games):
		_reset_board(main)
		var picked := {}
		var shuffled_keys := keys.duplicate()
		shuffled_keys.shuffle()
		var deck_names: Array[String] = []
		for pid in [1, 2, 3, 4]:
			var dk = shuffled_keys[(pid - 1) % shuffled_keys.size()]
			picked[pid] = dk
			deck_names.append("P%d=%s" % [pid, str(cache[dk].get("deckName", str(dk)))])
		print("  Game %d/%d: %s" % [g_idx + 1, num_games, " | ".join(deck_names)])

		main.local_player_id = 99
		main.deck_loader.load_and_spawn_all_decks(picked)

		var wait_frames := 0
		while main.deck_loader._pending_deck_loads > 0 and wait_frames < 1800:
			wait_frames += 1
			await process_frame

		if main.deck_loader._pending_deck_loads > 0:
			_assert_true(false, "Game %d deck loading timed out" % (g_idx + 1))
			continue

		for ui_name in ["FirstPlayerChoiceUI", "MulliganUI", "DiceRollBannerUI"]:
			var ui_n := main.get_node_or_null(ui_name)
			if ui_n and is_instance_valid(ui_n): ui_n.queue_free()
		main.mulligan_phase_active = false
		main.starting_player_id = 1
		main.turn_manager.set_starting_player(1)
		main.turn_manager.advance_turn_phase(false)

		var guard := 0
		var max_steps := turns_per_game * 220
		while main.turn_manager.turn_number <= turns_per_game and guard < max_steps:
			guard += 1
			var p_id: int = main.turn_manager.priority_player_id
			if main.ai_controller and main.ai_controller.should_ai_act_on_priority(p_id):
				main.ai_controller._execute_ai_step(p_id)
			else:
				main.turn_manager.pass_priority(true)
			if guard % 15 == 0:
				await process_frame

		if main.turn_manager.turn_number <= turns_per_game:
			var top_nm: String = str(main.active_stack[-1].name) if not main.active_stack.is_empty() else "Empty"
			print("    [STALL DIAG] Turn=%d Phase=%d ActiveP=%d PrioP=%d Stack=%d Top=%s" % [main.turn_manager.turn_number, main.turn_manager.current_turn_phase, main.turn_manager.active_player_id, main.turn_manager.priority_player_id, main.active_stack.size(), top_nm])
		_assert_true(main.turn_manager.turn_number > turns_per_game, "Cached-deck Game %d completed %d turns cleanly (Turn %d in %d steps)" % [g_idx + 1, turns_per_game, main.turn_manager.turn_number, guard])
	main.local_player_id = 1
	_end_suite("Suite 9")

# ------------------------------------------------------------------------------
# [10/10] New & Recently Added Features Delta
# ------------------------------------------------------------------------------

func _suite_10_new_features_delta(main: Node) -> void:
	_begin_suite("[10/10] Newly Added Features & Recent Changes Delta...")
	_reset_board(main)
	var tm: Node = main.turn_manager

	# 1. Host passing priority for AI seats must be accepted by remote clients
	tm.active_player_id = 3
	tm.priority_player_id = 3
	tm.priority_passes_count = 0
	tm.current_turn_phase = _TurnManager.TurnPhase.PRECOMBAT_MAIN
	tm.turn_number = 2
	main.local_player_id = 2

	main._on_network_action_received(1, "PASS_PRIORITY", {
		"passed_pid": 3,
		"turn": tm.turn_number,
		"phase": int(tm.current_turn_phase),
		"passes": tm.priority_passes_count
	})
	_assert_true(tm.priority_player_id == 4, "Client accepts Host PASS_PRIORITY for AI Seat 3 -> Seat 4")

	# 2. Client spoofing another seat's PASS_PRIORITY is rejected
	main._on_network_action_received(2, "PASS_PRIORITY", {"passed_pid": 4, "turn": tm.turn_number, "phase": int(tm.current_turn_phase)})
	_assert_true(tm.priority_player_id == 4, "Non-host client cannot pass priority for another seat")

	# 3. Remote yield state sync & local yield suppression
	main._on_network_action_received(1, "SET_YIELD_STATE", {"pid": 1, "yielding": true})
	_assert_true(bool(main.network_manager.seat_yielding.get(1, false)), "SET_YIELD_STATE tracks remote human yield status")

	tm.pass_until_my_turn = true
	tm.active_player_id = 3
	tm.priority_player_id = 2
	_assert_true(not tm.has_local_player_interaction(), "Yielding human seat suppresses blocking interaction on opponent turn")
	tm.pass_until_my_turn = false

	# 4. Auto-pass sequence token never locks out across rapid transitions
	var seq_before: int = tm._auto_pass_seq
	tm.invalidate_auto_pass()
	_assert_true(tm._auto_pass_seq > seq_before and tm._auto_pass_key.is_empty(), "invalidate_auto_pass advances sequence token cleanly")

	main.local_player_id = 1

	# 5. First-noncreature-spell-each-turn trigger (Esper Sentinel pattern)
	_reset_board(main)
	var sentinel := _make_card_node(main, {
		"name": "First Spell Watcher", "type_line": "Artifact Creature", "power": "1", "toughness": "1",
		"oracle_text": "Whenever an opponent casts their first noncreature spell each turn, draw a card."
	}, 1, true)
	_seed_library(main, 1, 5)
	var opp_inst1 := _make_card_node(main, {"name": "Opt 1", "type_line": "Instant", "oracle_text": ""}, 2, false)
	var opp_inst2 := _make_card_node(main, {"name": "Opt 2", "type_line": "Instant", "oracle_text": ""}, 2, false)
	main.check_and_queue_triggers("CAST", opp_inst1)
	var stack_after_1: int = main.active_stack.size()
	main.check_and_queue_triggers("CAST", opp_inst2)
	_assert_true(stack_after_1 == 1 and main.active_stack.size() == 1, "First noncreature spell each turn triggers once and ignores 2nd spell")

	# 6. Whole-hand wheel discard & greatest-discard draw (Windfall pattern)
	_reset_board(main)
	_seed_library(main, 1, 10)
	_seed_library(main, 2, 10)
	for _i in range(4): main.zone_manager.draw_card()
	for _j in range(2): main.zone_manager.draw_opponent_card(2)
	_AbilityResolver.execute_effect_text("Each player discards their hand, then draws cards equal to the greatest number of cards a player discarded this way.", null, null, main, 1)
	_assert_true(main.hand_cards.size() == 4 and main.player_hands[2].size() == 4, "Wheel effect discarded all hands and drew max discarded count (4)")

	# 7. Aura ability removal, base P/T 3/3, and type/color override (Kenrith's Transformation pattern)
	_reset_board(main)
	var big_dragon := _make_card_node(main, {
		"name": "Dragon", "type_line": "Creature — Dragon", "colors": ["R"], "power": "6", "toughness": "6",
		"oracle_text": "Flying\nWhenever Dragon attacks, draw a card."
	}, 2, true)
	var elk_aura := _make_card_node(main, {
		"name": "Transformation Aura", "type_line": "Enchantment — Aura",
		"oracle_text": "Enchant creature\nEnchanted creature loses all abilities and is a green Elk creature with base power and toughness 3/3."
	}, 1, false)
	main.zone_manager.attach_card_to_creature(elk_aura, big_dragon, false)
	_assert_true(big_dragon.abilities_removed and not big_dragon.has_keyword("flying") and int(big_dragon.dynamic_power) == 3 and int(big_dragon.dynamic_toughness) == 3, "Transformation Aura removes abilities and sets base P/T to 3/3")
	_assert_true("Elk" in big_dragon.type_overrides and "green" in big_dragon.color_overrides, "Transformation Aura sets Elk type and green color")

	# 8. Earthbend N target extraction, 0/0 + N +1/+1 counters + haste, and return tapped on death/exile
	_reset_board(main)
	_assert_true(_OracleParser.extract_target_requirement("Earthbend 4.") == "land you control" and _OracleParser.count_required_targets("Earthbend 4.") == 1, "OracleParser extracts 'land you control' target for Earthbend")
	var eb_land := _make_card_node(main, {"name": "Forest", "type_line": "Basic Land — Forest", "oracle_text": "{T}: Add {G}."}, 1, true)
	_AbilityResolver.execute_effect_text("Earthbend 4.", null, eb_land, main, 1)
	_assert_true(_MagicRules.is_creature(eb_land.card_data, 0, eb_land) and eb_land.has_keyword("haste") and int(eb_land.dynamic_power) == 4 and int(eb_land.dynamic_toughness) == 4, "Earthbend 4 animates land as 0/0 Creature with haste and four +1/+1 counters")
	main.zone_manager.move_to_graveyard(eb_land)
	_assert_true(eb_land.is_on_battlefield and eb_land.is_tapped and not _MagicRules.is_creature(eb_land.card_data, 0, eb_land), "Earthbent land returns to battlefield tapped as a noncreature land when it dies")

	# 9. Top-100 Commander Staples Rules Audit (Swords to Plowshares, Blasphemous Act, Stax Tax, Free-if-Commander, Teferi's Protection, Seedborn Muse, Cultivate)
	_reset_board(main)
	var stp_tgt := _make_card_node(main, {"name": "Big Beast", "type_line": "Creature — Beast", "power": "5", "toughness": "5"}, 2, true)
	_AbilityResolver.execute_effect_text("Exile target creature. Its controller gains life equal to its power.", null, stp_tgt, main, 1)
	_assert_true(not stp_tgt.is_on_battlefield and int(main.player_life[2]) == 45, "Swords to Plowshares exiled creature and controller gained life equal to its power (45)")

	_reset_board(main)
	var _c1 := _make_card_node(main, {"name": "Bear 1", "type_line": "Creature", "power": "2", "toughness": "2"}, 1, true)
	var _c2 := _make_card_node(main, {"name": "Bear 2", "type_line": "Creature", "power": "2", "toughness": "2"}, 2, true)
	var _arbiter := _make_card_node(main, {"name": "Tax Arbiter", "type_line": "Creature", "power": "2", "toughness": "4", "oracle_text": "Spells your opponents cast cost {1} more to cast."}, 2, true)
	var blas_red: int = _ContinuousEffectsEngine.get_cost_reduction({"name": "Blasphemous Act", "type_line": "Sorcery", "mana_cost": "{8}{R}", "oracle_text": "This spell costs {1} less to cast for each creature on the battlefield."}, 1, main.battlefield_lands, main.battlefield_non_lands)
	var tax_inc: int = _ContinuousEffectsEngine.get_cost_increase({"name": "Sol Ring", "type_line": "Artifact", "mana_cost": "{1}"}, 1, main.battlefield_lands, main.battlefield_non_lands)
	_assert_true(blas_red == 3 and _ContinuousEffectsEngine.apply_cost_reduction("{8}{R}", blas_red) == "{5}{R}" and tax_inc == 1, "Blasphemous Act self-cost reduction (3) & Grand Arbiter opponent tax (+1) work")

	_reset_board(main)
	var cmdr_n := _make_card_node(main, {"name": "Commander", "type_line": "Legendary Creature", "power": "3", "toughness": "3"}, 1, true)
	cmdr_n.set_meta("is_commander", true)
	var dummy_noncreat := _make_card_node(main, {"name": "Sol Ring", "type_line": "Artifact", "mana_cost": "{1}"}, 2, false)
	main.active_stack.append(dummy_noncreat)
	var fg_card := _make_card_node(main, {"name": "Fierce Guardianship", "type_line": "Instant", "mana_cost": "{2}{U}", "oracle_text": "If you control a commander, you may cast this spell without paying its mana cost.\nCounter target noncreature spell."}, 1, false)
	_assert_true(main.has_controlled_commander(1) and main._is_card_face_playable(fg_card, 0, false), "Free-if-Commander spell is playable with 0 mana when controlling a commander")
	main.active_stack.clear()

	_AbilityResolver.execute_effect_text("Your life total can't change and you gain protection from everything. All permanents you control phase out.", null, null, main, 1)
	main.modify_life(1, -10)
	_assert_true(int(main.player_life[1]) == 40 and bool(cmdr_n.get_meta("phased_out")), "Teferi's Protection phases out permanents and locks life total")

	_reset_board(main)
	var sb_muse := _make_card_node(main, {"name": "Seedborn Muse", "type_line": "Creature", "power": "2", "toughness": "4", "oracle_text": "Untap all permanents you control during each other player's untap step."}, 1, true)
	sb_muse.toggle_tap()
	main.turn_manager.active_player_id = 1
	main.turn_manager.current_turn_phase = _TurnManager.TurnPhase.CLEANUP
	main.turn_manager._step_single_phase()
	_assert_true(not sb_muse.is_tapped, "Seedborn Muse untaps controller's permanents during opponent's untap step")

	# 10. Ashnod sacrifice-if-you-do, Background commander-only grant, and Viper's Kiss ability suppression
	_reset_board(main)
	var ashnod := _make_card_node(main, {"name": "Ashnod, Flesh Mechanist", "type_line": "Legendary Creature", "power": "1", "toughness": "1"}, 1, true)
	_AbilityResolver.execute_effect_text("You may sacrifice another creature. If you do, create a tapped Powerstone token.", ashnod, null, main, 1)
	_assert_true(main.battlefield_non_lands.size() == 1, "Ashnod does NOT create Powerstone when no other creature can be sacrificed")

	var bg := _make_card_node(main, {"name": "Inspiring Background", "type_line": "Legendary Enchantment — Background", "oracle_text": 'Commander creatures you own have "Whenever this creature attacks, draw a card."'}, 1, true)
	_assert_true(bg.get_triggered_abilities().is_empty() and bg.parsed_abilities.get("granted_commander_abilities", []).size() == 1, "Background does NOT grant its commander ability to itself")

	var v_tgt := _make_card_node(main, {"name": "Grizzly Bears", "type_line": "Creature — Bear", "power": "2", "toughness": "2", "oracle_text": "{T}: Add {G}."}, 2, true)
	var v_kiss := _make_card_node(main, {"name": "Viper's Kiss", "type_line": "Enchantment — Aura", "oracle_text": "Enchant creature\nEnchanted creature gets -1/-1, and its activated abilities can't be activated."}, 1, false)
	main.zone_manager.attach_card_to_creature(v_kiss, v_tgt, false)
	_assert_true(main.is_activated_ability_suppressed(v_tgt), "Viper's Kiss suppresses activated abilities of enchanted creature")

	# 11. Single-player dialog pause guard (any open dialog pauses priority & phase progression)
	_reset_board(main)
	var dummy_dlg := Control.new()
	dummy_dlg.name = "GenericChoiceUI"
	main.add_child(dummy_dlg)
	main.turn_manager.current_turn_phase = _TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS
	main.turn_manager.priority_passes_count = 0
	main.turn_manager.pass_priority()
	main.turn_manager.advance_turn_phase(false)
	_assert_true(main.is_decision_popup_open() and main.turn_manager.priority_passes_count == 0 and main.turn_manager.current_turn_phase == _TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS, "Open dialog in single-player pauses pass_priority and advance_turn_phase")
	main.remove_child(dummy_dlg)
	dummy_dlg.queue_free()

	# 12. Unearth graveyard target extraction & Commander leaving combat clears attacking state
	_reset_board(main)
	var un_req: String = _OracleParser.extract_target_requirement("Return target creature card with mana value 3 or less from your graveyard to the battlefield.")
	_assert_true(_OracleParser.extract_target_zone(un_req) == "graveyard", "Unearth target zone resolves to 'graveyard' (not battlefield)")
	var gy_small := _make_card_node(main, {"name": "Small Bear", "type_line": "Creature", "cmc": 2, "power": "2", "toughness": "2"}, 1, false)
	var gy_big := _make_card_node(main, {"name": "Big Wurm", "type_line": "Creature", "cmc": 6, "power": "6", "toughness": "6"}, 1, false)
	_assert_true(_MagicRules.is_legal_target(gy_small, un_req, 1, null) and not _MagicRules.is_legal_target(gy_big, un_req, 1, null), "Unearth accepts CMC<=3 creature card and rejects CMC 6")

	var cmd_atk := _make_card_node(main, {"name": "Ashnod", "type_line": "Legendary Creature", "power": "1", "toughness": "1"}, 1, true)
	cmd_atk.set_meta("is_commander", true)
	cmd_atk.is_attacking = true
	cmd_atk.attacking_target_player_id = 2
	main.zone_manager.move_to_command_zone(cmd_atk)
	_assert_true(not cmd_atk.is_attacking and int(cmd_atk.attacking_target_player_id) == 0, "Leaving battlefield clears is_attacking and attacking_target_player_id")

	# 13. Unified Replacement Pipeline, Static Prohibition Bus, LKI, Timestamp Ordering, Stack Copy/Redirect & CR 704 SBAs
	_reset_board(main)
	var _doubler := _make_card_node(main, {"name": "Doubling Season", "type_line": "Enchantment", "oracle_text": "If an effect would create one or more tokens under your control, it creates twice that many of those tokens instead.\nIf an effect would put one or more counters on a permanent you control, it puts twice that many of those counters on that permanent instead."}, 1, true)
	var _scales := _make_card_node(main, {"name": "Hardened Scales", "type_line": "Enchantment", "oracle_text": "If one or more +1/+1 counters would be put on a creature you control, that many plus one +1/+1 counters are put on it instead."}, 1, true)
	var tok_target := _make_card_node(main, {"name": "Bear", "type_line": "Creature", "power": "2", "toughness": "2"}, 1, true)
	_assert_true(RulesReplacementAndStatic.apply_token_replacements(2, 1, main) == 4, "Replacement Pipeline doubles token creation (2 -> 4)")
	_assert_true(RulesReplacementAndStatic.apply_counter_replacements(tok_target, "+1/+1", 2, main) >= 5, "Replacement Pipeline stacks Hardened Scales + Doubling Season on +1/+1 counters")

	var _drannith := _make_card_node(main, {"name": "Drannith Magistrate", "type_line": "Creature", "power": "1", "toughness": "3", "oracle_text": "Your opponents can't cast spells from anywhere other than their hands."}, 2, true)
	var cast_chk := RulesReplacementAndStatic.can_cast_spell({"name": "Sol Ring", "type_line": "Artifact"}, "command", 1, main)
	_assert_true(not bool(cast_chk.get("allowed", true)), "Static Prohibition Bus blocks opponent casting from command zone under Drannith Magistrate")

	var _narset := _make_card_node(main, {"name": "Narset", "type_line": "Planeswalker", "oracle_text": "Each opponent can't draw more than one card each turn."}, 2, true)
	_assert_true(RulesReplacementAndStatic.can_player_draw_more(1, 0, main) and not RulesReplacementAndStatic.can_player_draw_more(1, 1, main), "Static Prohibition Bus blocks 2nd draw per turn under Narset")

	var _torpor := _make_card_node(main, {"name": "Torpor Orb", "type_line": "Artifact", "oracle_text": "Creatures entering don't cause abilities to trigger."}, 2, true)
	_assert_true(RulesReplacementAndStatic.are_etb_triggers_suppressed(tok_target, main), "Static Prohibition Bus suppresses creature ETB triggers under Torpor Orb")

	var _battle := _make_card_node(main, {"name": "Invasion", "type_line": "Battle — Siege", "defense": "4"}, 1, true)
	_battle.modify_named_counter("defense", -4)
	main.run_state_based_actions()
	_assert_true(not _battle.is_on_battlefield, "CR 704.5v sends 0-defense Battle to graveyard")

	_end_suite("Suite 10")

# ------------------------------------------------------------------------------
# Suite 11: Recent Mechanics Regression (Crawler, Sagas, Classes, Kykar, Tokens)
# ------------------------------------------------------------------------------

func _suite_11_recent_mechanics_regression(main: Node) -> void:
	_begin_suite("[Suite 11] Recent Mechanics Regression")
	_reset_board(main)

	# 1. Gingerbread Cabin ('three or more other Forests')
	var cabin := _make_card_node(main, {"name": "Gingerbread Cabin", "type_line": "Land — Forest", "oracle_text": "Gingerbread Cabin enters tapped unless you control three or more other Forests.\nWhen Gingerbread Cabin enters, if it entered untapped, create a Food token."}, 1, true)
	var f1 := _make_card_node(main, {"name": "Forest", "type_line": "Basic Land — Forest"}, 1, true)
	var f2 := _make_card_node(main, {"name": "Forest", "type_line": "Basic Land — Forest"}, 1, true)
	_assert_true(not _AbilityResolver.evaluate_condition("you control three or more other forests", cabin, main, 1), "Gingerbread Cabin condition false with 2 other Forests")
	var _f3 := _make_card_node(main, {"name": "Forest", "type_line": "Basic Land — Forest"}, 1, true)
	_assert_true(_AbilityResolver.evaluate_condition("you control three or more other forests", cabin, main, 1), "Gingerbread Cabin condition true with 3 other Forests")
	_assert_true(is_instance_valid(f1) and is_instance_valid(f2), "Forest fixtures valid")

	# 2. Scrawling Crawler ('Whenever an opponent draws a card, that player loses 1 life')
	_reset_board(main)
	var _crawler := _make_card_node(main, {"name": "Scrawling Crawler", "type_line": "Artifact Creature — Phyrexian Construct", "power": "3", "toughness": "2", "oracle_text": "Whenever an opponent draws a card, that player loses 1 life."}, 1, true)
	var p1_life_before: int = int(main.player_life.get(1, 40))
	var p2_life_before: int = int(main.player_life.get(2, 40))
	main.check_and_queue_triggers("DRAW", null, 2)
	while not main.active_stack.is_empty():
		main.resolve_top_stack_card()
	_assert_true(int(main.player_life.get(1, 40)) == p1_life_before and int(main.player_life.get(2, 40)) == p2_life_before - 1, "Scrawling Crawler drains drawing opponent (P2), not controller (P1)")

	# 3. Sagas (Chapter parsing, non-premature advance, SBA sacrifice after final chapter resolves)
	_reset_board(main)
	var saga := _make_card_node(main, {"name": "The Eldest Reborn", "type_line": "Enchantment — Saga", "oracle_text": "I — Each opponent sacrifices a creature or planeswalker.\nII — Each opponent discards a card.\nIII — Put target creature or planeswalker card from a graveyard onto the battlefield under your control."}, 1, true)
	saga.modify_named_counter("lore", 2)
	main.advance_sagas_for_player(1)
	_assert_true(saga.get_named_counter("lore") == 3 and saga.is_on_battlefield, "Saga stays on battlefield while Chapter III is on the stack")
	main.active_stack.clear()
	main.run_state_based_actions()
	_assert_true(not saga.is_on_battlefield, "CR 704.5s sacrifices Saga via SBA once lore >= max chapter and stack has no pending Saga ability")

	# 4. Classes (Level parsing, Lv.1 -> Lv.2, level-gated static/triggers)
	_reset_board(main)
	var cls := _make_card_node(main, {"name": "Wizard Class", "type_line": "Enchantment — Class", "oracle_text": "You have no maximum hand size.\n{2}{U}: Level 2\nWhen this Class becomes level 2, draw two cards.\n{4}{U}: Level 3"}, 1, true)
	_assert_true(bool(cls.parsed_abilities.get("is_class", false)) and int(cls.class_level) == 1, "Class parses as is_class and starts at Level 1")
	_AbilityResolver.execute_effect_text("Level 2", cls, null, main, 1)
	_assert_true(int(cls.class_level) == 2, "Resolving Level 2 advances Class to class_level == 2")

	# 5. Kykar / Subtype Sacrifice Filtering (Spirit vs Bird Wizard)
	_reset_board(main)
	var kykar := _make_card_node(main, {"name": "Kykar, Wind's Fury", "type_line": "Legendary Creature — Bird Wizard", "power": "3", "toughness": "3", "oracle_text": "Flying\nSacrifice a Spirit: Add {R}."}, 1, true)
	var spirit_tok := _make_card_node(main, {"name": "Spirit", "type_line": "Token Creature — Spirit", "power": "1", "toughness": "1"}, 1, true)
	var cands_kykar: Array[Node3D] = main.hud_manager.get_legal_sacrifice_candidates(kykar, "sacrifice a spirit")
	_assert_true(cands_kykar.size() == 1 and cands_kykar[0] == spirit_tok, "Sacrifice a Spirit selects only Spirit token and never Kykar itself")

	# 6. Ajani Token Creation vs Counter Placement
	_reset_board(main)
	var ajani := _make_card_node(main, {"name": "Ajani, Strength of the Pride", "type_line": "Legendary Planeswalker — Ajani", "loyalty": "5", "oracle_text": "[-2]: Create a 2/2 white Cat Soldier creature token named Ajani's Pridemate with \"Whenever you gain life, put a +1/+1 counter on this creature.\""}, 1, true)
	var bf_before: int = main.battlefield_non_lands.size()
	_AbilityResolver.execute_effect_text("Create a 2/2 white Cat Soldier creature token named Ajani's Pridemate with \"Whenever you gain life, put a +1/+1 counter on this creature.\"", ajani, null, main, 1)
	_assert_true(int(ajani.counter_amount) == 0 and main.battlefield_non_lands.size() == bf_before + 1, "Ajani -2 creates Ajani's Pridemate token instead of putting a +1/+1 counter on Ajani")
	var pridemate_tok: Node3D = main.battlefield_non_lands[-1]
	main.modify_life(1, 2)
	while not main.active_stack.is_empty():
		main.resolve_top_stack_card()
	_assert_true(int(pridemate_tok.counter_amount) == 1, "Ajani's Pridemate token triggers on life gain and gains a +1/+1 counter")

	# 7. Ajani +1 ('creatures you control plus planeswalkers you control') & Strict Type-Only Targeting
	_reset_board(main)
	var ajani_p := _make_card_node(main, {"name": "Ajani, Strength of the Pride", "type_line": "Legendary Planeswalker — Ajani", "loyalty": "5"}, 1, true)
	var _c1 := _make_card_node(main, {"name": "Savannah Lions", "type_line": "Creature — Cat", "power": "2", "toughness": "1"}, 1, true)
	var _c2 := _make_card_node(main, {"name": "Elite Vanguard", "type_line": "Creature — Human Soldier", "power": "2", "toughness": "1"}, 1, true)
	var _land_with_creat_text := _make_card_node(main, {"name": "Secluded Courtyard", "type_line": "Land", "oracle_text": "As Secluded Courtyard enters, choose a creature type."}, 1, true)
	var p1_l_before: int = int(main.player_life.get(1, 40))
	_AbilityResolver.execute_effect_text("You gain life equal to the number of creatures you control plus the number of planeswalkers you control.", ajani_p, null, main, 1)
	_assert_true(int(main.player_life.get(1, 40)) == p1_l_before + 3, "Ajani +1 gains 3 life for 2 creatures + 1 planeswalker")
	var cae_req: String = _OracleParser.extract_target_requirement("Exile target creature, artifact, or enchantment.")
	_assert_true(not _MagicRules.is_legal_target(_land_with_creat_text, cae_req, 1, null) and _MagicRules.is_legal_target(_c1, cae_req, 1, null), "Targeting 'creature, artifact, or enchantment' rejects Land with 'creature' in rules text")

	_end_suite("Suite 11")

func _suite_12_32_rules_updates(main: Node) -> void:
	_begin_suite("SUITE 12: 32 Engine & Comprehensive Rules Updates")

	# A. +1/+1 and -1/-1 counter annihilation (CR 704.5q)
	_reset_board(main)
	var c_ann := _make_card_node(main, {"name": "Runeclaw Bear", "type_line": "Creature — Bear", "power": "2", "toughness": "2"}, 1, true)
	c_ann.modify_counters(3)
	c_ann.modify_named_counter("-1/-1", 2)
	main.run_state_based_actions()
	_assert_true(int(c_ann.counter_amount) == 1 and int(c_ann.custom_counters.get("-1/-1", 0)) == 0, "CR 704.5q annihilates 3 +1/+1 and 2 -1/-1 counters to 1 +1/+1")

	# B. Mirror Box Legend Rule bypass
	_reset_board(main)
	var _mbox := _make_card_node(main, {"name": "Mirror Box", "type_line": "Artifact", "oracle_text": "The \"legend rule\" doesn\'t apply."}, 1, true)
	var _leg1 := _make_card_node(main, {"name": "Isamaru, Hound of Konda", "type_line": "Legendary Creature — Dog", "power": "2", "toughness": "2"}, 1, true)
	var _leg2 := _make_card_node(main, {"name": "Isamaru, Hound of Konda", "type_line": "Legendary Creature — Dog", "power": "2", "toughness": "2"}, 1, true)
	main.run_state_based_actions()
	_assert_true(_leg1.is_on_battlefield and _leg2.is_on_battlefield, "Mirror Box bypasses Legend Rule SBA for duplicate legends")

	# C. CR 613.8 Blood Moon vs Urborg dependency
	_reset_board(main)
	var _urb := _make_card_node(main, {"name": "Urborg, Tomb of Yawgmoth", "type_line": "Legendary Land", "oracle_text": "Each land is a Swamp in addition to its other land types."}, 1, true)
	var _bmoon := _make_card_node(main, {"name": "Blood Moon", "type_line": "Enchantment", "oracle_text": "Nonbasic lands are Mountains."}, 1, true)
	var _pl := _make_card_node(main, {"name": "Plains", "type_line": "Basic Land — Plains"}, 1, true)
	var _nonbasic := _make_card_node(main, {"name": "Command Tower", "type_line": "Land"}, 1, true)
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true("Swamp" in _pl.type_overrides and "Mountain" in _nonbasic.type_overrides and not ("Swamp" in _nonbasic.type_overrides), "CR 613.8 Blood Moon overrides nonbasic land to Mountain while basic Plains retains Swamp from Urborg")

	# D. CR 616.1 Counter replacement ordering (additive +1 before multiplicative *2)
	_reset_board(main)
	var _hs := _make_card_node(main, {"name": "Hardened Scales", "type_line": "Enchantment", "oracle_text": "If one or more +1/+1 counters would be put on a creature you control, that many plus one +1/+1 counters are put on it instead."}, 1, true)
	var _ds := _make_card_node(main, {"name": "Doubling Season", "type_line": "Enchantment", "oracle_text": "If an effect would put one or more counters on a permanent you control, it puts twice that many of those counters on that permanent instead."}, 1, true)
	var _tgt_c := _make_card_node(main, {"name": "Grizzly Bears", "type_line": "Creature — Bear", "power": "2", "toughness": "2"}, 1, true)
	var rep_cnt: int = RulesReplacementAndStatic.apply_counter_replacements(_tgt_c, "+1/+1", 1, main)
	_assert_true(rep_cnt == 4, "CR 616.1 orders +1 before *2: (1 + 1) * 2 == 4")

	# E. Effective X-spell CMC on stack & empty_mana_pool static guard
	_reset_board(main)
	var _xspell := _make_card_node(main, {"name": "Fireball", "type_line": "Sorcery", "mana_cost": "{X}{R}", "cmc": 1}, 1, false)
	_xspell.set_meta("chosen_x", 5)
	_assert_true(main.get_spell_effective_cmc(_xspell) == 6, "CR 202.3e X-spell effective CMC on stack equals 1 + X = 6")
	var _kruphix := _make_card_node(main, {"name": "Kruphix, God of Horizons", "type_line": "Legendary Enchantment Creature — God", "power": "4", "toughness": "7", "oracle_text": "If you would lose unspent mana, that mana becomes colorless instead."}, 1, true)
	main.mana_pool = {"W": 0, "U": 2, "B": 0, "R": 0, "G": 3, "C": 0}
	main.empty_mana_pool()
	_assert_true(int(main.mana_pool.get("C", 0)) == 5 and int(main.mana_pool.get("U", 0)) == 0, "Mana pool static guard converts unspent mana to colorless under Kruphix-style effect")

	# F. Fight protection & lifelink + Network checksum
	_reset_board(main)
	var _f_src := _make_card_node(main, {"name": "Vampire Nighthawk", "type_line": "Creature — Vampire", "power": "2", "toughness": "3", "oracle_text": "Flying, deathtouch, lifelink"}, 1, true)
	var _f_prot := _make_card_node(main, {"name": "White Knight", "type_line": "Creature — Human Knight", "power": "2", "toughness": "2", "colors": ["W"], "oracle_text": "Protection from black"}, 2, true)
	_f_src.card_data["colors"] = ["B"]
	var p1_life_f: int = int(main.player_life.get(1, 40))
	_AbilityResolver._handle_fight(_f_src, _f_prot, main)
	_assert_true(int(_f_prot.marked_damage) == 0 and int(_f_src.marked_damage) == 2, "Fight respects protection from black (0 damage to White Knight, 2 to Nighthawk)")
	var cs1: int = NetworkManager.compute_state_checksum(main)
	_assert_true(cs1 > 0, "NetworkManager.compute_state_checksum produces non-zero deterministic hash")

	# G. Phenax granted mill ability + CR 700.5 Devotion (Layer 4 & Expressions)
	_reset_board(main)
	var phenax := _make_card_node(main, {"name": "Phenax, God of Deception", "type_line": "Legendary Enchantment Creature — God", "mana_cost": "{3}{U}{B}", "power": "4", "toughness": "7", "oracle_text": "Indestructible\nAs long as your devotion to blue and black is less than seven, Phenax isn't a creature.\nCreatures you control have \"{T}: Target player mills X cards, where X is this creature's toughness.\""}, 1, true)
	var wall := _make_card_node(main, {"name": "Wall of Frost", "type_line": "Creature — Wall", "mana_cost": "{1}{U}{U}", "power": "0", "toughness": "7"}, 1, true)
	var hybrid_c := _make_card_node(main, {"name": "Nightveil Specter", "type_line": "Creature — Specter", "mana_cost": "{U/B}{U/B}{U/B}", "power": "2", "toughness": "3"}, 1, true)
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(phenax.get_activated_abilities().size() == 0 or not ("have" in str(phenax.get_activated_abilities()[0].get("cost_raw", "")).to_lower()), "Phenax does not parse static grant as its own activated ability")
	_assert_true(wall.get_activated_abilities().size() >= 1 and "mills x cards" in str(wall.get_activated_abilities()[-1].get("effect_raw", "")).to_lower(), "Phenax grants '{T}: Target player mills X cards...' to controlled creatures")
	# Devotion to U/B: Phenax (2) + Wall (2) + Specter (3 hybrid = 3, not 6) = 7
	var dev_ub: int = _MagicRules.get_devotion(1, ["U", "B"] as Array[String], main)
	_assert_true(dev_ub == 7 and _MagicRules.is_creature(phenax.card_data, 0, phenax), "CR 700.5 counts hybrid {U/B} once (total 7) and Phenax is a creature at 7 devotion")
	main.battlefield_non_lands.erase(hybrid_c)
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(_MagicRules.get_devotion(1, ["U", "B"] as Array[String], main) == 4 and not _MagicRules.is_creature(phenax.card_data, 0, phenax), "Phenax ceases to be a creature when devotion to blue and black drops below 7")
	_assert_true(phenax.get_activated_abilities().is_empty(), "Non-creature Phenax does not grant itself the Creatures-you-control mill ability")

	# H. Rooftop Storm & Omniscience alternative cost replacement effects
	_reset_board(main)
	var _rstorm := _make_card_node(main, {"name": "Rooftop Storm", "type_line": "Enchantment", "mana_cost": "{5}{U}", "oracle_text": "You may pay {0} rather than pay the mana cost for Zombie creature spells that you cast."}, 1, true)
	var _zomb_data := {"name": "Gravebane Zombie", "type_line": "Creature — Zombie", "mana_cost": "{3}{B}"}
	var _elf_data := {"name": "Llanowar Elves", "type_line": "Creature — Elf Druid", "mana_cost": "{G}"}
	var z_opts: Array = _ContinuousEffectsEngine.get_alternative_cast_options(_zomb_data, 1, main.battlefield_lands, main.battlefield_non_lands, true)
	var e_opts: Array = _ContinuousEffectsEngine.get_alternative_cast_options(_elf_data, 1, main.battlefield_lands, main.battlefield_non_lands, true)
	_assert_true(z_opts.size() == 1 and str(z_opts[0].get("cost", "")) == "{0}" and e_opts.is_empty(), "Rooftop Storm offers {0} for Zombie creature spells and not for non-Zombie creatures")

	# I. Amass (Zombies/Orcs/etc.) + Creature Type & Color tracking
	_reset_board(main)
	_AbilityResolver.execute_effect_text("Amass Orcs 2.", null, null, main, 1)
	var orc_army: Node3D = main.battlefield_non_lands[-1] if not main.battlefield_non_lands.is_empty() else null
	_assert_true(orc_army != null and int(orc_army.counter_amount) == 2 and "orc" in _MagicRules.get_effective_type_line(orc_army.card_data, 0, orc_army).to_lower(), "Amass Orcs 2 creates 0/0 Army with 2 +1/+1 counters and Orc subtype")
	_AbilityResolver.execute_effect_text("Amass Zombies 1.", null, null, main, 1)
	_assert_true(int(orc_army.counter_amount) == 3 and "zombie" in _MagicRules.get_effective_type_line(orc_army.card_data, 0, orc_army).to_lower(), "Amass Zombies 1 puts 1 +1/+1 counter on existing Army and adds Zombie subtype")
	_AbilityResolver.execute_effect_text("target creature becomes blue until end of turn", null, orc_army, main, 1)
	var cols_now: Array = _MagicRules.get_effective_color_words(orc_army.card_data, 0, orc_army)
	_assert_true("blue" in cols_now and not ("black" in cols_now), "Color change replaces black with blue until end of turn")

	# J. Lords, Anthems, Combined P/T + Keyword Grants & Opponent Debuffs
	_reset_board(main)
	var lord := _make_card_node(main, {"name": "Lord of the Accursed", "type_line": "Creature — Zombie", "power": "2", "toughness": "3", "oracle_text": "Other Zombies you control get +1/+1.\n{1}{B}, {T}: All Zombies gain menace until end of turn."}, 1, true)
	var z_ally := _make_card_node(main, {"name": "Gravebane Zombie", "type_line": "Creature — Zombie", "power": "3", "toughness": "2"}, 1, true)
	var opp_c := _make_card_node(main, {"name": "Grizzly Bears", "type_line": "Creature — Bear", "power": "2", "toughness": "2"}, 2, true)
	var debuff_lord := _make_card_node(main, {"name": "Elesh Norn, Grand Cenobite", "type_line": "Legendary Creature — Phyrexian Praetor", "power": "4", "toughness": "7", "oracle_text": "Vigilance\nOther creatures you control get +2/+2.\nCreatures your opponents control get -2/-2."}, 1, true)
	var kw_lord := _make_card_node(main, {"name": "Merfolk Mistbinder", "type_line": "Creature — Merfolk Wizard", "power": "2", "toughness": "2", "oracle_text": "Other Merfolk you control get +1/+1 and have vigilance."}, 1, true)
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(z_ally.dynamic_power == 6 and z_ally.dynamic_toughness == 5 and lord.dynamic_power == 4, "Lord of the Accursed + Elesh Norn buff ally Zombie (+3/+3) and Lord (+2/+2, excluding self from own 'Other')")
	_assert_true(opp_c.dynamic_power == 0 and opp_c.dynamic_toughness == 0, "Creatures your opponents control get -2/-2 reduces opponent 2/2 to 0/0")
	_AbilityResolver.execute_effect_text("All Zombies gain menace until end of turn.", lord, null, main, 1)
	_assert_true(z_ally.has_keyword("menace") and lord.has_keyword("menace") and not opp_c.has_keyword("menace"), "Lord of the Accursed activated ability grants menace to all Zombies until end of turn")

	_end_suite("Suite 12")


func _suite_13_cr_subsystems_and_ux(main: Node) -> void:
	_begin_suite("Suite 13: Script Compilation, CR 310/614/616/701.15/702.61/707/709.5 & UX")

	# A. Verify all core GDScript files compile cleanly
	var all_scripts: Array[String] = [
		"AIController.gd", "AbilityResolver.gd", "CameraControls.gd", "Card3D.gd",
		"CardManager.gd", "CombatManager.gd", "ComprehensiveRules.gd", "ContinuousEffectsEngine.gd",
		"ControllerInputHandler.gd", "DeckLoader.gd", "DeckStorageAndImporter.gd", "DiceRoller3D.gd",
		"DungeonManager.gd", "EventBus.gd", "GameSerializer.gd", "HUDManager.gd",
		"HUDMatchDialogs.gd", "HUDMultiplayerLobby.gd", "HUDZoneAndAbilityMenus.gd", "MagicRules.gd",
		"Main.gd", "ManaSystem.gd", "NetworkManager.gd", "OracleParser.gd",
		"RoomEnvironment3D.gd", "RulesReplacementAndStatic.gd", "ScryfallService.gd", "SoundManager.gd",
		"TableVisualsManager.gd", "TargetingArcManager.gd", "TurnManager.gd", "ZoneManager.gd"
	]
	var comp_ok := true
	for sn in all_scripts:
		var res := ResourceLoader.load("res://" + sn)
		if res == null:
			comp_ok = false
			print("  [COMPILE FAIL] res://" + sn)
	_assert_true(comp_ok, "All 32 core GDScript files load and compile cleanly")

	# B. Replacement Effect Ordering (CR 614.5 & 616.1)
	_reset_board(main)
	var _torbran := _make_card_node(main, {"name": "Torbran, Thane of Red Fell", "type_line": "Legendary Creature — Dwarf Noble", "colors": ["R"], "power": "2", "toughness": "4", "oracle_text": "If a red source you control would deal damage to an opponent or a permanent an opponent controls, it deals that much damage plus 2 instead."}, 1, true)
	var _furnace := _make_card_node(main, {"name": "Furnace of Rath", "type_line": "Enchantment", "colors": ["R"], "oracle_text": "If a source would deal damage to a permanent or player, it deals double that damage to that permanent or player instead."}, 1, true)
	var _red_src := _make_card_node(main, {"name": "Prodigal Pyromancer", "type_line": "Creature — Human Wizard", "colors": ["R"], "power": "1", "toughness": "1"}, 1, true)
	var _opp_c := _make_card_node(main, {"name": "Hill Giant", "type_line": "Creature", "power": "3", "toughness": "3"}, 2, true)
	var dmg_out: int = _RulesReplacementAndStatic.apply_damage_replacements(_red_src, _opp_c, 3, false, main)
	_assert_true(dmg_out == 8, "CR 616.1 affected defender orders Furnace (x2) before Torbran (+2): 3*2+2 = 8 (not 10)")
	var _h_scales := _make_card_node(main, {"name": "Hardened Scales", "type_line": "Enchantment", "colors": ["G"], "oracle_text": "If one or more +1/+1 counters would be put on a creature you control, that many plus one +1/+1 counters are put on it instead."}, 1, true)
	var _d_season := _make_card_node(main, {"name": "Doubling Season", "type_line": "Enchantment", "colors": ["G"], "oracle_text": "If an effect would put one or more counters on a permanent you control, it puts twice that many of those counters on that permanent instead."}, 1, true)
	var cnt_out: int = _RulesReplacementAndStatic.apply_counter_replacements(_red_src, "+1/+1", 1, main)
	_assert_true(cnt_out == 4, "CR 616.1 affected controller orders Hardened Scales (+1) before Doubling Season (x2): (1+1)*2 = 4")

	# C. Regeneration (CR 701.15)
	_reset_board(main)
	var regen_c := _make_card_node(main, {"name": "River Boa", "type_line": "Creature — Snake", "power": "2", "toughness": "1"}, 1, true)
	_AbilityResolver.execute_effect_text("Regenerate target creature.", regen_c, regen_c, main, 1)
	_assert_true(int(regen_c.regeneration_shields) == 1, "Regenerate grants 1 regeneration shield")
	regen_c.marked_damage = 3
	var saved_r: bool = main.try_save_from_destruction(regen_c)
	_assert_true(saved_r and regen_c.is_tapped and regen_c.marked_damage == 0 and int(regen_c.regeneration_shields) == 0, "Regeneration shield taps creature, clears damage, and consumes shield")

	# D. Battles / Sieges (CR 310), Rooms (CR 709.5) & Layer 1 Copy Exceptions (CR 707.9)
	_reset_board(main)
	var battle_d := {"name": "Invasion of Zendikar", "type_line": "Battle — Siege", "defense": "3", "layout": "transform", "card_faces": [{"name": "Invasion of Zendikar", "type_line": "Battle — Siege", "defense": "3", "oracle_text": ""}, {"name": "Awakened Skyclave", "type_line": "Creature — Elemental", "power": "4", "toughness": "4"}]}
	_assert_true(_MagicRules.is_battle(battle_d) and _MagicRules.is_siege(battle_d), "MagicRules identifies Battle and Siege subtypes")
	var room_d := {"name": "Central Elevator // Promising Stairs", "layout": "split", "type_line": "Enchantment — Room", "card_faces": [{"name": "Central Elevator", "type_line": "Enchantment — Room", "oracle_text": "Left half text"}, {"name": "Promising Stairs", "type_line": "Enchantment — Room", "oracle_text": "Right half text"}]}
	var room_n := _make_card_node(main, room_d, 1, true)
	room_n.unlocked_rooms.assign([1])
	var r_txt: String = _OracleParser.get_active_oracle_text_for_permanent(room_n)
	_assert_true(("Right half text" in r_txt) and not ("Left half text" in r_txt), "Rooms only expose oracle text of unlocked doors")
	var leg_clone := _make_card_node(main, {"name": "Clone", "type_line": "Creature — Shapeshifter", "power": "0", "toughness": "0"}, 1, true)
	leg_clone.set_meta("copy_of_card_data", {"name": "Ghalta, Primal Hunger", "type_line": "Legendary Creature — Elder Dinosaur", "power": "12", "toughness": "12"})
	leg_clone.set_meta("copy_except_nonlegendary", true)
	leg_clone.set_meta("copy_except_pt", Vector2i(1, 1))
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(not ("legendary" in str(leg_clone.card_data.get("type_line", "")).to_lower()) and str(leg_clone.card_data.get("power", "")) == "1", "Layer 1 copy exceptions strip Legendary and set 1/1")

	# E. Auto-Yield (F6) break on threat & Mana-Tap Undo
	main.turn_manager.pass_until_my_turn = true
	main.turn_manager.break_yield_on_threat("Unit Test Threat")
	_assert_true(not main.turn_manager.pass_until_my_turn, "break_yield_on_threat clears Auto-Yield")
	_reset_board(main)
	var forest := _make_card_node(main, {"name": "Forest", "type_line": "Basic Land — Forest", "produced_mana": ["G"]}, 1, true)
	forest.toggle_tap()
	main.mana_pool["G"] = 1
	main.mana_system.recent_mana_taps.append({"card": forest, "colors": ["G"], "restricted": false, "life_paid": 0})
	var undone_m: int = main.mana_system.undo_recent_mana_taps()
	_assert_true(undone_m == 1 and not forest.is_tapped and int(main.mana_pool.get("G", 0)) == 0, "undo_recent_mana_taps untaps source and refunds mana pool")

	# F. CR 800.4a Elimination Cleanup, CR 903.9a/b Commander Timing, Ring-bearer Tier 1
	_reset_board(main)
	var stolen_c := _make_card_node(main, {"name": "Runeclaw Bear", "type_line": "Creature — Bear", "power": "2", "toughness": "2"}, 1, true)
	stolen_c.set_meta("control_override_player_id", 2)
	main.set_monarch(2)
	main._eliminate_player(2)
	_assert_true(not stolen_c.has_meta("control_override_player_id") and main.monarch_player_id != 2, "CR 800.4a elimination ends stolen control and passes Monarch")
	main.eliminated_players[2] = false
	_reset_board(main)
	var rb_c := _make_card_node(main, {"name": "Frodo", "type_line": "Creature — Halfling", "power": "1", "toughness": "3"}, 1, true)
	main.tempt_by_ring(1)
	_assert_true(rb_c.has_custom_status("Ring-bearer") and "legendary" in _MagicRules.get_effective_type_line(rb_c.card_data, 0, rb_c).to_lower(), "Ring-bearer Tier 1 grants Legendary status")
	var big_blk := _make_card_node(main, {"name": "Colossal Dreadmaw", "type_line": "Creature — Dinosaur", "power": "6", "toughness": "6"}, 2, true)
	_assert_true(not main.combat_manager.can_creature_block(rb_c, big_blk), "Ring-bearer Tier 1 cannot be blocked by creature with greater power")

	# G. CR 104.2-4 Platinum Angel / Alt Win, CR 721 End the Turn, CR 704.3 SBA Loop
	_reset_board(main)
	var plat := _make_card_node(main, {"name": "Platinum Angel", "type_line": "Artifact Creature — Angel", "power": "4", "toughness": "4", "oracle_text": "Flying\nYou can't lose the game and your opponents can't win the game."}, 1, true)
	main.player_life[1] = -5
	_assert_true(not main.can_player_lose(1) and not main.can_player_win(2), "Platinum Angel prevents P1 from losing at -5 life and P2 from winning")
	_AbilityResolver.execute_effect_text("You win the game.", plat, null, main, 2)
	_assert_true(not main.game_over_shown, "P2 win effect blocked while P1 controls Platinum Angel")
	main.player_life[1] = 40
	var dummy_s := _make_card_node(main, {"name": "Lightning Bolt", "type_line": "Instant", "oracle_text": "Deal 3 damage to any target."}, 1, false)
	main.active_stack.append(dummy_s)
	_AbilityResolver.execute_effect_text("End the turn.", null, null, main, 1)
	_assert_true(main.active_stack.is_empty() and main.turn_manager.current_turn_phase == _TurnManager.TurnPhase.CLEANUP, "CR 721 End the turn exiles stack and jumps to Cleanup")

	# H. Tier 2: Opalescence + March of the Machines Layer 4/7b & Split Second + GameSerializer
	_reset_board(main)
	var march := _make_card_node(main, {"name": "March of the Machines", "type_line": "Enchantment", "mana_cost": "{3}{U}", "cmc": 4, "oracle_text": "Each noncreature artifact is an artifact creature with power and toughness each equal to its mana value."}, 1, true)
	var sol_ring := _make_card_node(main, {"name": "Sol Ring", "type_line": "Artifact", "mana_cost": "{1}", "cmc": 1, "oracle_text": "{T}: Add {C}{C}."}, 1, true)
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(_MagicRules.is_creature(sol_ring.card_data, 0, sol_ring) and sol_ring.dynamic_power == 1 and sol_ring.dynamic_toughness == 1, "March of the Machines animates Sol Ring into a 1/1 artifact creature")
	sol_ring.regeneration_shields = 2
	var ser_d: Dictionary = _GameSerializer._serialize_card(sol_ring, "battlefield_non_land", 0, main)
	_assert_true(int(ser_d.get("regeneration_shields", 0)) == 2, "GameSerializer preserves regeneration_shields")

	# I. Doran (CR 510.1a), Suspected (CR 701.57), Populate (CR 701.24), Exert (CR 701.44), Trinisphere (CR 601.2f)
	_reset_board(main)
	var doran := _make_card_node(main, {"name": "Doran, the Siege Tower", "type_line": "Legendary Creature — Treefolk Shaman", "power": "0", "toughness": "5", "oracle_text": "Each creature assigns combat damage equal to its toughness rather than its power."}, 1, true)
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(main.combat_manager._get_combat_damage_stat(doran) == 5, "CR 510.1a Doran assigns combat damage equal to toughness (5)")
	_AbilityResolver.execute_effect_text("Suspect target creature.", doran, doran, main, 1)
	_assert_true(doran.has_keyword("menace") and not main.combat_manager.can_creature_block(doran, doran), "CR 701.57 Suspected grants menace and prevents blocking")
	var trini := _make_card_node(main, {"name": "Trinisphere", "type_line": "Artifact", "oracle_text": "As long as Trinisphere is untapped, each spell that would cost less than three mana to cast costs three mana to cast."}, 1, true)
	var floored: String = _ContinuousEffectsEngine.apply_trinisphere_floor("{R}", main.battlefield_lands, main.battlefield_non_lands)
	_assert_true(floored == "{2}{R}", "CR 601.2f Trinisphere raises {R} to {2}{R}")

	# J. Enters Tapped & Attacking (CR 506.3) + Clash (CR 701.23)
	_reset_board(main)
	var atk_tok := _make_card_node(main, {"name": "Soldier", "type_line": "Token Creature — Soldier", "power": "1", "toughness": "1"}, 1, true)
	main.set_creature_entering_attacking(atk_tok, 1)
	_assert_true(atk_tok.is_tapped and bool(atk_tok.get("is_attacking")) and int(atk_tok.get("attacking_target_player_id")) > 1, "CR 506.3 set_creature_entering_attacking sets tapped, attacking, and opponent target")
	var my_top := _make_card_node(main, {"name": "Emrakul", "type_line": "Creature", "cmc": 15}, 1, false)
	var opp_top := _make_card_node(main, {"name": "Island", "type_line": "Land", "cmc": 0}, 2, false)
	main.library_stack.append(my_top)
	main.player_libraries[2].append(opp_top)
	_AbilityResolver.execute_effect_text("Clash with an opponent.", null, null, main, 1)
	_assert_true(main.has_meta("last_clash_won") and bool(main.get_meta("last_clash_won")), "CR 701.23 Clash compares top library MV (15 vs 0) and records win")

	# K. Additional Lands (Exploration), Tainted Remedy, Training Grounds, Lab Maniac
	_reset_board(main)
	var _explo := _make_card_node(main, {"name": "Exploration", "type_line": "Enchantment", "oracle_text": "You may play an additional land on each of your turns."}, 1, true)
	_assert_true(main.get_max_lands_per_turn(1) == 2, "Exploration increases max lands per turn to 2")
	var _tainted := _make_card_node(main, {"name": "Tainted Remedy", "type_line": "Enchantment", "oracle_text": "If an opponent would gain life, that player loses that much life instead."}, 2, true)
	main.player_life[1] = 40
	main.modify_life(1, 5)
	_assert_true(main.player_life[1] == 35, "Tainted Remedy flips P1 5 life gain into 5 life loss (40 -> 35)")
	var _tg := _make_card_node(main, {"name": "Training Grounds", "type_line": "Enchantment", "oracle_text": "Activated abilities of creatures you control cost {2} less to activate. This effect can't reduce the mana in that cost to less than one mana."}, 1, true)
	var _sliver := _make_card_node(main, {"name": "Bear", "type_line": "Creature — Bear", "power": "2", "toughness": "2"}, 1, true)
	var tg_red: int = _ContinuousEffectsEngine.get_activated_ability_cost_reduction(_sliver, 1, main.battlefield_lands, main.battlefield_non_lands)
	_assert_true(_ContinuousEffectsEngine.apply_activated_cost_reduction("{2}{U}", tg_red) == "{U}" and _ContinuousEffectsEngine.apply_activated_cost_reduction("{2}", tg_red) == "{1}", "Training Grounds reduces {2}{U} to {U} and floors {2} at {1}")

	# L. Face-down P/T backdrop hidden & "attacks while you control power 4 or greater"
	_reset_board(main)
	var lib_card_chk := _make_card_node(main, {"name": "Runeclaw Bear", "type_line": "Creature — Bear", "power": "2", "toughness": "2"}, 1, false)
	lib_card_chk.setup_library()
	var pt_bd: Node = lib_card_chk.pt_badge_label.get_node_or_null("BezierBackdrop") if lib_card_chk.pt_badge_label else null
	_assert_true(lib_card_chk.pt_badge_label != null and not lib_card_chk.pt_badge_label.visible and (pt_bd == null or not pt_bd.visible), "Face-down library card hides P/T badge and its BezierBackdrop")
	var ruby_c := _make_card_node(main, {
		"name": "Ruby, Daring Tracker", "type_line": "Legendary Creature — Human Scout", "power": "1", "toughness": "2",
		"oracle_text": "Haste\nWhenever Ruby, Daring Tracker attacks while you control a creature with power 4 or greater, Ruby gets +2/+2 until end of turn."
	}, 1, true)
	main.check_and_queue_triggers("ATTACK", ruby_c)
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	main.run_state_based_actions()
	var ruby_no_big: bool = int(ruby_c.dynamic_power) == 1 and int(ruby_c.dynamic_toughness) == 2
	var _big_ally := _make_card_node(main, {"name": "Beast", "type_line": "Creature — Beast", "power": "4", "toughness": "4"}, 1, true)
	main.check_and_queue_triggers("ATTACK", ruby_c)
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	main.run_state_based_actions()
	_assert_true(ruby_no_big and int(ruby_c.dynamic_power) == 3 and int(ruby_c.dynamic_toughness) == 4, "'attacks while you control a creature with power 4 or greater' gates +2/+2 properly")
	var tres_bf_before: int = main.battlefield_non_lands.size()
	_AbilityResolver.execute_effect_text("Create a tapped Treasure token.", ruby_c, null, main, 1)
	var tres_tok: Node3D = main.battlefield_non_lands[-1] if main.battlefield_non_lands.size() > tres_bf_before else null
	_assert_true(tres_tok != null and "treasure" in str(tres_tok.card_data.get("name", "")).to_lower() and tres_tok.is_tapped, "Creating a tapped Treasure token enters the battlefield tapped")
	_reset_board(main)
	var ai_orc := _make_card_node(main, {"name": "Orc", "type_line": "Creature — Orc", "power": "3", "toughness": "3"}, 2, true)
	var p1_elf := _make_card_node(main, {"name": "Elf", "type_line": "Creature — Elf", "power": "2", "toughness": "4"}, 1, true)
	var domri_spell := _make_card_node(main, {"name": "Domri's Ambush", "type_line": "Sorcery", "oracle_text": "Put a +1/+1 counter on target creature you control. Then that creature deals damage equal to its power to target creature or planeswalker you don't control."}, 2, false)
	var d_tgts = main.ai_controller.pick_ai_target(2, domri_spell.card_data["oracle_text"].to_lower(), domri_spell)
	_assert_true(d_tgts is Array and d_tgts.size() == 2 and d_tgts[0] == ai_orc and d_tgts[1] == p1_elf, "AI picks [own creature, opp creature] for Domri's Ambush")
	_AbilityResolver.execute_effect_text(domri_spell.card_data["oracle_text"], domri_spell, d_tgts, main, 2)
	_assert_true(int(ai_orc.counter_amount) == 1 and int(ai_orc.marked_damage) == 0 and int(p1_elf.marked_damage) == 4, "Domri's Ambush buffs ally (+1/+1) and deals 4 damage to enemy without damaging ally")
	var prey_spell := _make_card_node(main, {"name": "Prey Upon", "type_line": "Sorcery", "oracle_text": "Target creature you control fights target creature you don't control."}, 2, false)
	_AbilityResolver.execute_effect_text(prey_spell.card_data["oracle_text"], prey_spell, [ai_orc, p1_elf], main, 2)
	_assert_true(int(ai_orc.marked_damage) == 2 and int(p1_elf.marked_damage) == 8, "Prey Upon 2-target fight deals mutual power damage between the two creatures")
	_seed_library(main, 1, 5)
	_seed_library(main, 2, 5)
	var sok := _make_card_node(main, {
		"name": "Sokrates, Athenian Teacher", "type_line": "Legendary Creature — Human Advisor", "power": "0", "toughness": "4",
		"oracle_text": "As long as Sokrates, Athenian Teacher is untapped, you have hexproof.\n{T}: Until end of turn, target creature gains \"If this creature would deal combat damage to a player, prevent that damage. If damage is prevented this way, its controller and that player each draw half that many cards, rounded down.\""
	}, 1, true)
	var opp_bolt := _make_card_node(main, {"name": "Bolt", "type_line": "Instant"}, 2, false)
	_assert_true(not _MagicRules.is_legal_target(1, "any target", 2, opp_bolt), "Sokrates grants P1 hexproof while untapped")
	sok.toggle_tap()
	_assert_true(_MagicRules.is_legal_target(1, "any target", 2, opp_bolt), "Sokrates stops granting hexproof when tapped")
	var p1_h_before: int = main.hand_cards.size()
	var p2_h_before: int = main.player_hands[2].size()
	var p1_l_sok: int = int(main.player_life[1])
	_AbilityResolver.execute_effect_text("Until end of turn, target creature gains \"If this creature would deal combat damage to a player, prevent that damage. If damage is prevented this way, its controller and that player each draw half that many cards, rounded down.\"", sok, ai_orc, main, 1)
	main.combat_manager._deal_combat_damage_to_player(ai_orc, 1, 5)
	_assert_true(int(main.player_life[1]) == p1_l_sok and main.hand_cards.size() == p1_h_before + 2 and main.player_hands[2].size() == p2_h_before + 2, "Sokrates prevents combat damage to player and both players draw half rounded down (5 -> 2)")

	var d_temp := _make_card_node(main, {
		"name": "Dragon Tempest", "type_line": "Enchantment",
		"oracle_text": "Whenever a creature you control with flying enters, it gains haste until end of turn.\nWhenever a Dragon you control enters, it deals X damage to any target, where X is the number of Dragons you control."
	}, 1, true)
	var ground_bear := _make_card_node(main, {"name": "Grizzly Bears", "type_line": "Creature — Bear", "power": "2", "toughness": "2"}, 1, true)
	main.check_and_queue_triggers("ETB", ground_bear)
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	_assert_true(not d_temp.has_keyword("haste") and not ground_bear.has_keyword("haste"), "Dragon Tempest does not trigger or grant haste when a non-flying creature enters")
	var sky_drake := _make_card_node(main, {"name": "Wind Drake", "type_line": "Creature — Drake", "power": "2", "toughness": "2", "oracle_text": "Flying"}, 1, true)
	main.check_and_queue_triggers("ETB", sky_drake)
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	_assert_true(not d_temp.has_keyword("haste") and sky_drake.has_keyword("haste"), "Dragon Tempest grants haste to the entering flying creature, not to itself")

	var big_baloth := _make_card_node(main, {"name": "Rumbling Baloth", "type_line": "Creature — Beast", "power": "4", "toughness": "4"}, 1, true)
	var frostkite := _make_card_node(main, {
		"name": "Deceptive Frostkite", "type_line": "Creature — Bird Illusion", "power": "1", "toughness": "1",
		"oracle_text": "You may have this creature enter as a copy of a creature you control with power 4 or greater, except it has flying and is a Dragon in addition to its other types."
	}, 1, false)
	main.active_stack.append(frostkite)
	main.resolve_top_stack_card()
	main.run_state_based_actions()
	_assert_true(frostkite.is_on_battlefield and str(frostkite.card_data.get("name", "")) == "Rumbling Baloth" and int(frostkite.dynamic_power) == 4 and frostkite.has_keyword("flying") and "dragon" in str(frostkite.card_data.get("type_line", "")).to_lower(), "Deceptive Frostkite copies a power 4+ creature with flying and Dragon added")
	main.zone_manager.move_to_graveyard(frostkite)
	_assert_true(str(frostkite.card_data.get("name", "")) == "Deceptive Frostkite", "Clone reverts to its original card_data upon leaving the battlefield")

	var ann_spell := _make_card_node(main, {"name": "Opt", "type_line": "Instant", "mana_cost": "{U}", "oracle_text": "Scry 1. Draw a card."}, 1, false)
	main.hand_cards.append(ann_spell)
	var stack_b4: int = main.active_stack.size()
	main.zone_manager.announce_spell_to_stack(ann_spell)
	_assert_true(ann_spell in main.active_stack and not (ann_spell in main.hand_cards) and main.active_stack.size() == stack_b4 + 1, "CR 601.2a announce_spell_to_stack moves spell onto stack without finalizing")
	main.zone_manager.cancel_announced_spell(ann_spell)
	_assert_true((ann_spell in main.hand_cards) and not (ann_spell in main.active_stack), "CR 601.2a cancel_announced_spell returns cancelled spell back to hand")
	var div_sp := _make_card_node(main, {"name": "Twin Bolt", "type_line": "Instant", "oracle_text": "Twin Bolt deals 4 damage divided as you choose among one or two targets."}, 1, false)
	var d_spec: Dictionary = _OracleParser.extract_division_spec(div_sp.card_data["oracle_text"].to_lower())
	_assert_true(d_spec.get("kind", "") == "damage" and int(d_spec.get("amount", 0)) == 4 and int(d_spec.get("max_targets", 0)) == 2, "OracleParser extracts CR 601.2d division spec")
	var d_t1 := _make_card_node(main, {"name": "Bear A", "type_line": "Creature — Bear", "power": "2", "toughness": "4"}, 2, true)
	var d_t2 := _make_card_node(main, {"name": "Bear B", "type_line": "Creature — Bear", "power": "2", "toughness": "4"}, 2, true)
	div_sp.set_meta("target_divisions", [3, 1])
	_AbilityResolver.execute_effect_text(div_sp.card_data["oracle_text"], div_sp, [d_t1, d_t2], main, 1)
	_assert_true(int(d_t1.marked_damage) == 3 and int(d_t2.marked_damage) == 1, "CR 601.2d divided damage applies exact [3, 1] split")
	var cnt_sp := _make_card_node(main, {"name": "Verdurous", "type_line": "Sorcery", "oracle_text": "Distribute 3 +1/+1 counters among one, two, or three target creatures you control."}, 1, false)
	cnt_sp.set_meta("target_divisions", [2, 1])
	_AbilityResolver.execute_effect_text(cnt_sp.card_data["oracle_text"], cnt_sp, [d_t1, d_t2], main, 1)
	_assert_true(int(d_t1.counter_amount) == 2 and int(d_t2.counter_amount) == 1, "CR 601.2d distributed counters apply exact [2, 1] split")

	main.turn_manager.active_player_id = 3
	var apnap_3: Array[int] = main.get_apnap_player_order(false)
	_assert_true(apnap_3.size() == 4 and apnap_3[0] == 3 and apnap_3[1] == 4 and apnap_3[2] == 1 and apnap_3[3] == 2, "CR 101.4 get_apnap_player_order starts at active player and proceeds clockwise")
	main.turn_manager.active_player_id = 1
	var no_draw_stax := _make_card_node(main, {"name": "Omen Lock", "type_line": "Artifact", "oracle_text": "Players can't draw cards."}, 2, true)
	_assert_true(not _RulesReplacementAndStatic.can_player_draw_more(1, 0, main), "CR 101.2 'Players can't draw cards' blocks draws")
	main.zone_manager.move_to_graveyard(no_draw_stax)
	var cage := _make_card_node(main, {"name": "Grafdigger's Cage", "type_line": "Artifact", "oracle_text": "Creature cards in graveyards and libraries can't enter the battlefield."}, 2, true)
	var gy_bear := _make_card_node(main, {"name": "GY Bear", "type_line": "Creature — Bear", "power": "2", "toughness": "2"}, 1, false)
	main.graveyard_stack.append(gy_bear)
	main.zone_manager.move_to_battlefield_from_zone(gy_bear, 1, false)
	_assert_true(not gy_bear.is_on_battlefield and (gy_bear in main.graveyard_stack), "CR 101.2 Grafdigger's Cage blocks creature entering battlefield from graveyard")
	main.zone_manager.move_to_graveyard(cage)
	var p2_angel := _make_card_node(main, {"name": "Platinum Angel", "type_line": "Artifact Creature — Angel", "power": "4", "toughness": "4", "oracle_text": "Flying\nYou can't lose the game and your opponents can't win the game."}, 2, true)
	main.concede_game(2)
	_assert_true(main.is_player_eliminated(2), "CR 101.1 concede_game eliminates player even with Platinum Angel")

	var keruga := {"name": "Keruga, the Macrosage", "type_line": "Legendary Creature — Dinosaur Hippo", "oracle_text": "Companion — Your starting deck contains only cards with mana value 3 or greater and land cards.", "cmc": 5.0}
	var legal_keruga_deck := [{"name": "Forest", "type_line": "Basic Land — Forest", "cmc": 0.0}, {"name": "Cultivate", "type_line": "Sorcery", "cmc": 3.0}]
	var illegal_keruga_deck := [{"name": "Llanowar Elves", "type_line": "Creature — Elf Druid", "cmc": 1.0}]
	_assert_true(bool(_MagicRules.validate_companion_restriction(keruga, legal_keruga_deck).get("valid", false)), "CR 702.139a Keruga companion validation passes on MV 3+ deck")
	_assert_true(not bool(_MagicRules.validate_companion_restriction(keruga, illegal_keruga_deck).get("valid", true)), "CR 702.139a Keruga companion validation rejects MV < 3 nonland card")
	var comp_n := _make_card_node(main, keruga, 1, false)
	comp_n.set_meta("is_companion", true)
	main.command_zone_cards.append(comp_n)
	main.player_command_zones[1].append(comp_n)
	main.player_companion_used[1] = false
	main.mana_pool["C"] = 6
	main.turn_manager.active_player_id = 1
	main.turn_manager.priority_player_id = 1
	main.turn_manager.current_turn_phase = _TurnManager.TurnPhase.PRECOMBAT_MAIN
	var act1: bool = main.activate_companion_special_action(comp_n, 1)
	var act2: bool = main.activate_companion_special_action(comp_n, 1)
	_assert_true(act1 and not act2 and (comp_n in main.hand_cards) and not (comp_n in main.command_zone_cards), "CR 702.139c Companion {3} special action puts companion into hand once per game")

	# N. CR 603.2d Trigger Doublers ("triggers an additional time")
	_reset_board(main)
	var panh := _make_card_node(main, {"name": "Panharmonicon", "type_line": "Artifact", "oracle_text": "If an artifact or creature entering causes a triggered ability of a permanent you control to trigger, that ability triggers an additional time."}, 1, true)
	var soul_w := _make_card_node(main, {"name": "Soul Warden", "type_line": "Creature — Human Cleric", "power": "1", "toughness": "1", "oracle_text": "Whenever another creature enters, you gain 1 life."}, 1, true)
	var once_etb := _make_card_node(main, {"name": "Once Bot", "type_line": "Creature — Construct", "power": "1", "toughness": "1", "oracle_text": "Whenever another creature enters, you gain 1 life. This ability triggers only once each turn."}, 1, true)
	main.player_life[1] = 40
	var etb_bear := _make_card_node(main, {"name": "Grizzly Bears", "type_line": "Creature — Bear", "power": "2", "toughness": "2"}, 1, true)
	main.check_and_queue_triggers("ETB", etb_bear)
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	_assert_true(int(main.player_life[1]) == 43, "Panharmonicon doubles Soul Warden (+2) while CR 603.2d caps 'only once each turn' (+1)")
	main.zone_manager.move_to_graveyard(panh)
	main.zone_manager.move_to_graveyard(once_etb)
	var teysa := _make_card_node(main, {"name": "Teysa Karlov", "type_line": "Legendary Creature — Human Advisor", "power": "2", "toughness": "4", "oracle_text": "If a creature dying causes a triggered ability of a permanent you control to trigger, that ability triggers an additional time."}, 1, true)
	var opp_cut := _make_card_node(main, {"name": "Opp Cutthroat", "type_line": "Creature — Human", "power": "1", "toughness": "1", "oracle_text": "Whenever a creature dies, you gain 1 life."}, 2, true)
	main.player_life[2] = 40
	var p1_sac := _make_card_node(main, {"name": "Doomed Traveler", "type_line": "Creature — Human", "power": "1", "toughness": "1", "oracle_text": "When Doomed Traveler dies, you gain 1 life."}, 1, true)
	main.player_life[1] = 40
	main.check_and_queue_triggers("DIE", p1_sac)
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	_assert_true(int(main.player_life[1]) == 42 and int(main.player_life[2]) == 41, "Teysa Karlov doubles controller's death trigger (+2) without doubling opponent's (+1)")
	var isshin := _make_card_node(main, {"name": "Isshin, Two Heavens as One", "type_line": "Legendary Creature — Human Samurai", "power": "3", "toughness": "4", "oracle_text": "If a creature attacking causes a triggered ability of a permanent you control to trigger, that ability triggers an additional time."}, 1, true)
	var atk_looter := _make_card_node(main, {"name": "Attack Gainer", "type_line": "Creature — Elf", "power": "2", "toughness": "2", "oracle_text": "Whenever Attack Gainer attacks, you gain 1 life."}, 1, true)
	main.player_life[1] = 40
	main.check_and_queue_triggers("ATTACK", atk_looter)
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	_assert_true(int(main.player_life[1]) == 42, "Isshin doubles attack triggers (+2)")
	var throne := _make_card_node(main, {"name": "Roaming Throne", "type_line": "Artifact Creature — Golem", "power": "4", "toughness": "4", "oracle_text": "If a triggered ability of another creature you control of the chosen type triggers, it triggers an additional time."}, 1, true)
	throne.set_meta("chosen_creature_type", "Elf")
	main.player_life[1] = 40
	main.check_and_queue_triggers("ATTACK", atk_looter)
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	_assert_true(int(main.player_life[1]) == 43, "Roaming Throne (Elf) stacks with Isshin for 3x attack triggers (+3)")
	var veyran := _make_card_node(main, {"name": "Veyran, Voice of Duality", "type_line": "Legendary Creature — Efreet Wizard", "power": "2", "toughness": "2", "oracle_text": "If you cast or copy an instant or sorcery spell and that spell causes a triggered ability of a permanent you control to trigger, that ability triggers an additional time."}, 1, true)
	var ping_wiz := _make_card_node(main, {"name": "Guttersnipe", "type_line": "Creature — Goblin Shaman", "power": "2", "toughness": "2", "oracle_text": "Whenever you cast an instant or sorcery spell, you gain 1 life."}, 1, true)
	var opt_sp := _make_card_node(main, {"name": "Opt", "type_line": "Instant", "oracle_text": "Draw a card."}, 1, false)
	main.player_life[1] = 40
	main.check_and_queue_triggers("CAST", opt_sp)
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	_assert_true(int(main.player_life[1]) == 42, "Veyran doubles instant/sorcery cast trigger (+2)")
	var greenw := _make_card_node(main, {"name": "Ancient Greenwarden", "type_line": "Creature — Elemental", "power": "5", "toughness": "7", "oracle_text": "If a land entering causes a triggered ability of a permanent you control to trigger, that ability triggers an additional time."}, 1, true)
	var landfall_c := _make_card_node(main, {"name": "Grazing Gladehart", "type_line": "Creature — Antelope", "power": "2", "toughness": "2", "oracle_text": "Whenever a land you control enters, you gain 2 life."}, 1, true)
	var etb_forest := _make_card_node(main, {"name": "Forest", "type_line": "Basic Land — Forest"}, 1, true)
	main.player_life[1] = 40
	main.check_and_queue_triggers("ETB", etb_forest)
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	_assert_true(int(main.player_life[1]) == 44, "Ancient Greenwarden doubles landfall ETB trigger (+4)")
	var crusher := _make_card_node(main, {"name": "Dr. Beverly Crusher", "type_line": "Legendary Creature — Human Doctor", "power": "2", "toughness": "2", "oracle_text": "If you gaining life causes a triggered ability of a permanent you control to trigger, that ability triggers an additional time.\nWhenever you gain life, put a +1/+1 counter on Dr. Crusher."}, 1, true)
	main.modify_life(1, 2)
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	_assert_true(int(crusher.counter_amount) == 2, "Dr. Beverly Crusher doubles her own life-gain trigger (+2 counters)")

	# O. "As long as ___" Continuous Effects & Counter-Conditional Anthems
	_reset_board(main)
	var votb := _make_card_node(main, {"name": "Voice of the Blessed", "type_line": "Creature — Spirit Cleric", "power": "2", "toughness": "2", "oracle_text": "Whenever you gain life, put a +1/+1 counter on Voice of the Blessed.\nAs long as Voice of the Blessed has four or more +1/+1 counters on it, it has flying and vigilance.\nAs long as Voice of the Blessed has ten or more +1/+1 counters on it, it has indestructible."}, 1, true)
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(not votb.has_keyword("flying") and not votb.has_keyword("vigilance") and not votb.has_keyword("indestructible"), "Voice of the Blessed has no flying/vigilance/indestructible at 0 counters")
	votb.counter_amount = 4
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(votb.has_keyword("flying") and votb.has_keyword("vigilance") and not votb.has_keyword("indestructible"), "Voice of the Blessed gains flying and vigilance at 4 +1/+1 counters")
	votb.counter_amount = 10
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(votb.has_keyword("flying") and votb.has_keyword("vigilance") and votb.has_keyword("indestructible"), "Voice of the Blessed gains indestructible at 10 +1/+1 counters")

	var ascendant := _make_card_node(main, {"name": "Serra Ascendant", "type_line": "Creature — Human Monk", "power": "1", "toughness": "1", "oracle_text": "Lifelink\nAs long as you have 30 or more life, Serra Ascendant gets +5/+5 and has flying."}, 1, true)
	main.player_life[1] = 20
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(ascendant.dynamic_power == 1 and not ascendant.has_keyword("flying"), "Serra Ascendant is 1/1 without flying at 20 life")
	main.player_life[1] = 40
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(ascendant.dynamic_power == 6 and ascendant.dynamic_toughness == 6 and ascendant.has_keyword("flying"), "Serra Ascendant gets +5/+5 and flying at 40 life")

	var kird := _make_card_node(main, {"name": "Kird Ape", "type_line": "Creature — Ape", "power": "1", "toughness": "1", "oracle_text": "Kird Ape gets +1/+2 as long as you control a Forest."}, 1, true)
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(kird.dynamic_power == 1 and kird.dynamic_toughness == 1, "Kird Ape is 1/1 without a Forest")
	_make_card_node(main, {"name": "Forest", "type_line": "Basic Land — Forest"}, 1, true)
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(kird.dynamic_power == 2 and kird.dynamic_toughness == 3, "Kird Ape gets +1/+2 with trailing 'as long as you control a Forest'")

	var falconer := _make_card_node(main, {"name": "Abzan Falconer", "type_line": "Creature — Human Soldier", "power": "2", "toughness": "3", "oracle_text": "Each creature you control with a +1/+1 counter on it has flying."}, 1, true)
	var no_ctr := _make_card_node(main, {"name": "Silvercoat Lion", "type_line": "Creature — Cat", "power": "2", "toughness": "2"}, 1, true)
	var has_ctr := _make_card_node(main, {"name": "Runeclaw Bear", "type_line": "Creature — Bear", "power": "2", "toughness": "2"}, 1, true)
	has_ctr.counter_amount = 1
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(has_ctr.has_keyword("flying") and not no_ctr.has_keyword("flying"), "Abzan Falconer grants flying only to creatures with +1/+1 counters")

	var cmd_anthem := _make_card_node(main, {"name": "Loyal Captain", "type_line": "Creature — Human", "power": "2", "toughness": "2", "oracle_text": "As long as you control your commander, creatures you control get +1/+1 and have vigilance."}, 1, true)
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(no_ctr.dynamic_power == 2 and not no_ctr.has_keyword("vigilance"), "Commander-conditional anthem inactive without commander")
	var my_cmd := _make_card_node(main, {"name": "Isamaru, Hound of Konda", "type_line": "Legendary Creature — Dog", "power": "2", "toughness": "2"}, 1, true)
	my_cmd.set_meta("is_commander", true)
	_ContinuousEffectsEngine.recalculate_layers(main.battlefield_lands, main.battlefield_non_lands, main)
	_assert_true(no_ctr.dynamic_power == 3 and no_ctr.has_keyword("vigilance"), "Commander-conditional anthem grants +1/+1 and vigilance when commander is controlled")

	# P. Mana Vault (intervening-if tapped & doesn't untap) + Recumbent Bliss (can't attack or block)
	_reset_board(main)
	var mvault := _make_card_node(main, {"name": "Mana Vault", "type_line": "Artifact", "mana_cost": "{1}", "oracle_text": "Mana Vault doesn't untap during your untap step.\nAt the beginning of your upkeep, you may pay {4}. If you do, untap Mana Vault.\nAt the beginning of your draw step, if Mana Vault is tapped, it deals 1 damage to you.\n{T}: Add {C}{C}{C}."}, 1, true)
	mvault.is_tapped = false
	main.turn_manager.active_player_id = 1
	main.player_life[1] = 40
	main.check_and_queue_triggers("DRAW_STEP", null)
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	_assert_true(int(main.player_life[1]) == 40, "Untapped Mana Vault does NOT deal draw step damage")
	mvault.is_tapped = true
	main.zone_manager.untap_all(1)
	_assert_true(bool(mvault.is_tapped), "Mana Vault doesn't untap during your untap step")
	main.check_and_queue_triggers("DRAW_STEP", null)
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	_assert_true(int(main.player_life[1]) == 39, "Tapped Mana Vault deals 1 damage at draw step")

	var bliss_host := _make_card_node(main, {"name": "Hill Giant", "type_line": "Creature — Giant", "power": "3", "toughness": "3"}, 1, true)
	var bliss_aura := _make_card_node(main, {"name": "Recumbent Bliss", "type_line": "Enchantment — Aura", "oracle_text": "Enchant creature\nEnchanted creature can't attack or block.\nAt the beginning of your upkeep, you may gain 1 life."}, 2, true)
	bliss_aura.attached_to = bliss_host
	bliss_host.attachments.append(bliss_aura)
	_assert_true(_CombatManager.is_creature_cant_attack(bliss_host) and _CombatManager.is_creature_cant_block(bliss_host), "Recumbent Bliss prevents enchanted creature from attacking or blocking")
	_assert_true(not main.turn_manager._has_eligible_attackers(1), "TurnManager excludes creatures enchanted with Recumbent Bliss from eligible attackers")
	var opp_atk_b := _make_card_node(main, {"name": "Grizzly Bears", "type_line": "Creature — Bear", "power": "2", "toughness": "2"}, 2, true)
	_assert_true(not _CombatManager.can_creature_block(opp_atk_b, bliss_host), "CombatManager prevents creature enchanted with Recumbent Bliss from blocking")

	# Q. Merieke Ri Berit (Conditional Theft, Choose Not to Untap, Untap/LTB Destroy No-Regen) + Delayed Flicker + AI Bounce Land
	_reset_board(main)
	var merieke := _make_card_node(main, {"name": "Merieke Ri Berit", "type_line": "Legendary Creature — Human", "power": "1", "toughness": "1", "oracle_text": "You may choose not to untap Merieke Ri Berit during your untap step.\n{T}: Gain control of target creature for as long as you control Merieke Ri Berit.\nWhen Merieke Ri Berit leaves the battlefield or becomes untapped, destroy that creature. It can't be regenerated."}, 1, true)
	var opp_vamp := _make_card_node(main, {"name": "Vampire", "type_line": "Creature — Vampire", "power": "3", "toughness": "3"}, 2, true)
	opp_vamp.regeneration_shields = 1
	merieke.is_tapped = true
	_AbilityResolver.execute_effect_text("Gain control of target creature for as long as you control Merieke Ri Berit.", merieke, opp_vamp, main, 1)
	_assert_true(main.get_card_controller_id(opp_vamp) == 1, "Merieke gains control of target creature")
	main.turn_manager.active_player_id = 1
	main.zone_manager.untap_all(1)
	_assert_true(bool(merieke.is_tapped), "AI/Soak keeps Merieke tapped while controlling stolen creature")
	merieke.toggle_tap()
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	_assert_true(not opp_vamp.is_on_battlefield, "Untapping Merieke destroys stolen creature bypassing regeneration shield")

	var opp_beast := _make_card_node(main, {"name": "Baloth", "type_line": "Creature — Beast", "power": "4", "toughness": "4"}, 2, true)
	merieke.is_tapped = true
	_AbilityResolver.execute_effect_text("Gain control of target creature for as long as you control Merieke Ri Berit.", merieke, opp_beast, main, 1)
	main.zone_manager.remove_from_battlefield(merieke)
	while not main.active_stack.is_empty(): main.resolve_top_stack_card()
	_assert_true(not opp_beast.is_on_battlefield, "Merieke leaving battlefield triggers LTB and destroys stolen creature")

	var flk_c := _make_card_node(main, {"name": "Cloudblazer", "type_line": "Creature — Human Scout", "power": "2", "toughness": "2"}, 1, true)
	_AbilityResolver.execute_effect_text("Exile target creature. Return it to the battlefield under its owner's control at the beginning of the next end step.", null, flk_c, main, 1)
	_assert_true(not flk_c.is_on_battlefield and (flk_c in main.exile_stack), "Delayed flicker exiles creature until end step")
	main.turn_manager.current_turn_phase = TurnManager.TurnPhase.END
	main.turn_manager._step_single_phase()
	_assert_true(flk_c.is_on_battlefield and main.get_card_controller_id(flk_c) == 1, "Delayed flicker returns creature to battlefield at next end step")

	_reset_board(main)
	var b_isl := _make_card_node(main, {"name": "Island", "type_line": "Basic Land — Island", "oracle_text": "{T}: Add {U}."}, 2, true)
	var b_cha := _make_card_node(main, {"name": "Simic Growth Chamber", "type_line": "Land", "oracle_text": "Simic Growth Chamber enters tapped.\nWhen Simic Growth Chamber enters, return a land you control to its owner's hand."}, 2, true)
	b_isl.is_tapped = false
	b_cha.is_tapped = true
	_AbilityResolver._handle_return_to_hand("return a land you control to its owner's hand", b_cha, null, main, 2, Callable())
	_assert_true(b_cha.is_on_battlefield and not b_isl.is_on_battlefield and b_isl.is_tapped, "AI taps untapped Island and bounces it instead of newly played bounce land")

	_end_suite("Suite 13")
