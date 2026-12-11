extends SceneTree

# ==============================================================================
# COMMANDER AT HOME — HEADLESS AI SELF-PLAY TRAINER
# Runs N full 4-AI Commander games headlessly to accelerate AI weight & card
# win-rate learning in user://ai_learning_profile.json.
#
# Usage:
#   godot --headless --path . --script res://train_ai.gd -- [options]
#   Options:
#     --games=25         Number of 4-AI games to simulate (default 25)
#     --turns=18         Max turns per game before scoring leader (default 18)
#     --explore=0.14     Per-seat weight exploration noise (default 0.14)
#     --difficulty=tuned tuned | cedh (default tuned)
#     --reset            Reset ai_learning_profile.json before training
# ==============================================================================

var _GameSerializer: GDScript
var _TurnManager: GDScript

func _initialize() -> void:
	call_deferred("_run_training")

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
	if main.ai_controller:
		main.ai_controller.reset_match_telemetry()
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
		var ui_n := main.get_node_or_null(n_name)
		if ui_n and is_instance_valid(ui_n):
			ui_n.queue_free()

func _pick_leader_pid(main: Node) -> int:
	var best_pid := 1
	var best_score := -999999.0
	for pid in [1, 2, 3, 4]:
		if main.is_player_eliminated(pid): continue
		var life: float = float(main.player_life.get(pid, 0))
		var board_val: float = 0.0
		for p in main.battlefield_non_lands + main.battlefield_lands:
			if is_instance_valid(p) and main.get_card_controller_id(p) == pid:
				board_val += 2.0 + (float(p.dynamic_power) * 0.5 if MagicRules.is_creature(p.card_data, 0, p) else 0.0)
		var sc: float = life + board_val
		if sc > best_score:
			best_score = sc
			best_pid = pid
	return best_pid

func _run_training() -> void:
	await process_frame
	var num_games := 25
	var max_turns := 18
	var explore := 0.14
	var diff_str := "tuned"
	var do_reset := false

	for u_arg in OS.get_cmdline_user_args():
		var a := str(u_arg).strip_edges()
		if a.begins_with("--games="):
			num_games = maxi(1, a.substr(8).to_int())
		elif a.begins_with("--turns="):
			max_turns = maxi(4, a.substr(8).to_int())
		elif a.begins_with("--explore="):
			explore = clampf(a.substr(10).to_float(), 0.0, 0.40)
		elif a.begins_with("--difficulty="):
			diff_str = a.substr(13).strip_edges().to_lower()
		elif a == "--reset":
			do_reset = true

	_GameSerializer = load("res://GameSerializer.gd")
	_TurnManager = load("res://TurnManager.gd")

	var main_scene := load("res://Main.tscn") as PackedScene
	if main_scene == null:
		printerr("FATAL: Could not load res://Main.tscn")
		quit(1)
		return

	var main := main_scene.instantiate()
	main.set_meta("is_soak_test", true)
	main.set_meta("is_ai_training", true)
	root.add_child(main)
	await process_frame
	await process_frame

	var ds := main.get_node_or_null("DeckSelectorUI")
	if ds and is_instance_valid(ds):
		ds.queue_free()
	await process_frame

	if do_reset and main.ai_controller:
		main.ai_controller.reset_learning_profile()
		print("[AI Trainer] Reset ai_learning_profile.json to defaults.")

	if main.ai_controller:
		main.ai_controller.training_exploration = explore
		main.ai_controller.difficulty = AIController.Difficulty.CEDH if diff_str == "cedh" else AIController.Difficulty.TUNED

	var cache: Dictionary = main.deck_loader._load_deck_cache()
	var keys: Array = cache.keys()
	if keys.is_empty():
		printerr("[AI Trainer] No cached decks found in user://deck_cache.json. Import at least 1 deck in-game first.")
		quit(1)
		return

	print("\n====================================================================")
	print("  COMMANDER AT HOME — HEADLESS AI SELF-PLAY TRAINER")
	print("====================================================================")
	print("  Games: %d | Max Turns: %d | Explore: %.2f | Difficulty: %s | Decks: %d" % [num_games, max_turns, explore, diff_str.to_upper(), keys.size()])
	if main.ai_controller:
		print("  Start State: %s" % main.ai_controller.get_learning_summary())
		print("  Start Weights: %s\n" % JSON.stringify(main.ai_controller._learning_profile.get("weights", {})))

	var total_start := Time.get_ticks_msec()
	var total_turns_run := 0
	var elim_wins := 0

	for g_idx in range(num_games):
		var g_start := Time.get_ticks_msec()
		_reset_board(main)
		var picked := {}
		var shuffled := keys.duplicate()
		shuffled.shuffle()
		var names: Array[String] = []
		for pid in [1, 2, 3, 4]:
			var dk = shuffled[(pid - 1) % shuffled.size()]
			picked[pid] = dk
			names.append("P%d=%s" % [pid, str(cache[dk].get("deckName", str(dk)))])

		main.local_player_id = 99
		main.deck_loader.load_and_spawn_all_decks(picked)

		var wait_f := 0
		while main.deck_loader._pending_deck_loads > 0 and wait_f < 1800:
			wait_f += 1
			await process_frame
		if main.deck_loader._pending_deck_loads > 0:
			print("  [SKIP] Game %d deck load timed out." % (g_idx + 1))
			continue

		for ui_name in ["FirstPlayerChoiceUI", "MulliganUI", "DiceRollBannerUI"]:
			var ui_n := main.get_node_or_null(ui_name)
			if ui_n and is_instance_valid(ui_n): ui_n.queue_free()
		main.mulligan_phase_active = false
		main.starting_player_id = 1
		main.turn_manager.set_starting_player(1)
		main.turn_manager.advance_turn_phase(false)

		var guard := 0
		var max_steps := max_turns * 240
		while not main.game_over_shown and main.turn_manager.turn_number <= max_turns and guard < max_steps:
			guard += 1
			var p_id: int = main.turn_manager.priority_player_id
			if main.ai_controller and main.ai_controller.should_ai_act_on_priority(p_id):
				main.ai_controller._execute_ai_step(p_id)
			else:
				main.turn_manager.pass_priority(true)
			if guard % 20 == 0:
				await process_frame

		var turns_done: int = mini(main.turn_manager.turn_number, max_turns)
		total_turns_run += turns_done
		var win_tag := "Elimination"
		if main.game_over_shown:
			elim_wins += 1
		else:
			win_tag = "Scored Leader"
			var leader := _pick_leader_pid(main)
			if main.ai_controller:
				main.ai_controller.record_game_outcome(leader)

		var g_ms := Time.get_ticks_msec() - g_start
		print("  [%d/%d] %s (%d turns, %d steps, %d ms) | %s" % [g_idx + 1, num_games, win_tag, turns_done, guard, g_ms, " / ".join(names)])

	var total_sec := float(Time.get_ticks_msec() - total_start) / 1000.0
	print("\n====================================================================")
	print("  TRAINING COMPLETE in %.1fs (%d games, %d total turns, %d KO wins)" % [total_sec, num_games, total_turns_run, elim_wins])
	if main.ai_controller:
		print("  %s" % main.ai_controller.get_learning_summary())
		print("  Learned Weights: %s" % JSON.stringify(main.ai_controller._learning_profile.get("weights", {})))
		var cs: Dictionary = main.ai_controller._learning_profile.get("card_stats", {})
		var ranked: Array[Dictionary] = []
		for cn in cs.keys():
			var d: Dictionary = cs[cn]
			var gp: int = int(d.get("played", 0))
			if gp >= 3:
				var wr: float = (float(d.get("wins", 0)) + 1.0) / (float(gp) + 4.0)
				ranked.append({"name": cn, "gp": gp, "wins": int(d.get("wins", 0)), "wr": wr})
		ranked.sort_custom(func(a: Dictionary, b: Dictionary): return float(a["wr"]) > float(b["wr"]))
		print("  Top Learned Cards (min 3 games, Bayesian WR):")
		for i in range(mini(10, ranked.size())):
			var r: Dictionary = ranked[i]
			print("    %2d. %-30s %d/%d wins (%.1f%%)" % [i + 1, str(r["name"]), int(r["wins"]), int(r["gp"]), float(r["wr"]) * 100.0])
	print("====================================================================\n")
	quit(0)
