class_name AIController
extends Node

func _get_eb() -> Node:
	return get_node_or_null("/root/EventBus")


enum Difficulty { CASUAL, TUNED, CEDH }

const LEARNING_PROFILE_PATH := "user://ai_learning_profile.json"
const MIN_WEIGHT := 0.55
const MAX_WEIGHT := 1.65
const LEARNING_RATE := 0.08
const MAX_CARD_STATS := 3000

var engine: Node = null
var difficulty: int = Difficulty.TUNED
var training_exploration: float = 0.0
var _is_thinking: bool = false
var _ai_free_actions_this_turn: int = 0
var _ai_last_turn_num: int = -1
var _responded_stack_ids: Dictionary = {}
var _eot_acted_turn_by_pid: Dictionary = {}

# Persistent learning state across matches
var _learning_profile: Dictionary = {}
var _match_telemetry: Dictionary = {}
var _seat_weight_deltas: Dictionary = {}
var _match_outcome_recorded: bool = false

func setup(main_engine: Node) -> void:
	engine = main_engine
	_load_learning_profile()
	reset_match_telemetry()

func reset_match_telemetry() -> void:
	_match_telemetry.clear()
	_seat_weight_deltas.clear()
	_responded_stack_ids.clear()
	_eot_acted_turn_by_pid.clear()
	_match_outcome_recorded = false
	var w_keys: Array = (_learning_profile.get("weights", {}) as Dictionary).keys()
	for pid in [1, 2, 3, 4]:
		_match_telemetry[pid] = {
			"cards_played": [],
			"roles": {"early_ramp": 0, "card_draw": 0, "commander_tempo": 0, "board_wipe_patience": 0, "aggression": 0, "hold_interaction": 0, "removal_patience": 0},
			"eliminated_turn": -1
		}
		if training_exploration > 0.0:
			var deltas: Dictionary = {}
			for wk in w_keys:
				deltas[wk] = randf_range(-training_exploration, training_exploration)
			_seat_weight_deltas[pid] = deltas

func _default_learning_profile() -> Dictionary:
	return {
		"version": 1,
		"games_played": 0,
		"ai_wins": 0,
		"weights": {
			"early_ramp": 1.05,
			"card_draw": 1.05,
			"commander_tempo": 1.0,
			"board_wipe_patience": 1.0,
			"aggression": 1.0,
			"hold_interaction": 1.05,
			"removal_patience": 1.0
		},
		"card_stats": {}
	}

func _load_learning_profile() -> void:
	_learning_profile = _default_learning_profile()
	if not FileAccess.file_exists(LEARNING_PROFILE_PATH):
		return
	var f := FileAccess.open(LEARNING_PROFILE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		var pd := parsed as Dictionary
		_learning_profile["games_played"] = int(pd.get("games_played", 0))
		_learning_profile["ai_wins"] = int(pd.get("ai_wins", 0))
		if pd.get("weights") is Dictionary:
			var w_in: Dictionary = pd["weights"]
			var w_out: Dictionary = _learning_profile["weights"]
			for k in w_out.keys():
				if w_in.has(k):
					w_out[k] = clampf(float(w_in[k]), MIN_WEIGHT, MAX_WEIGHT)
		if pd.get("card_stats") is Dictionary:
			_learning_profile["card_stats"] = (pd["card_stats"] as Dictionary).duplicate(true)

func _save_learning_profile() -> void:
	var f := FileAccess.open(LEARNING_PROFILE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_learning_profile, "\t"))
		f.close()

func reset_learning_profile() -> void:
	_learning_profile = _default_learning_profile()
	_save_learning_profile()

func get_learning_summary() -> String:
	var gp: int = int(_learning_profile.get("games_played", 0))
	var aw: int = int(_learning_profile.get("ai_wins", 0))
	return "AI Learned Matches: %d (AI Wins: %d)" % [gp, aw]

func _get_weight(key: String, pid: int = -1) -> float:
	if difficulty == Difficulty.CASUAL:
		return 1.0
	var weights: Dictionary = _learning_profile.get("weights", {})
	var base_w: float = float(weights.get(key, 1.0))
	if pid > 0 and _seat_weight_deltas.has(pid):
		base_w += float((_seat_weight_deltas[pid] as Dictionary).get(key, 0.0))
	return clampf(base_w, MIN_WEIGHT, MAX_WEIGHT)

func _record_ai_decision(pid: int, role: String, card_name: String = "") -> void:
	if not _match_telemetry.has(pid):
		return
	var t: Dictionary = _match_telemetry[pid]
	var roles: Dictionary = t.get("roles", {})
	if not role.is_empty():
		roles[role] = int(roles.get(role, 0)) + 1
	if not card_name.is_empty():
		var played: Array = t.get("cards_played", [])
		if not (card_name in played):
			played.append(card_name)

func record_player_eliminated(pid: int, turn_num: int) -> void:
	if _match_telemetry.has(pid):
		var t: Dictionary = _match_telemetry[pid]
		if int(t.get("eliminated_turn", -1)) < 0:
			t["eliminated_turn"] = turn_num

func record_game_outcome(winner_pid: int) -> void:
	if _match_outcome_recorded:
		return
	_match_outcome_recorded = true
	if _learning_profile.is_empty():
		_load_learning_profile()

	var gp_total: int = int(_learning_profile.get("games_played", 0)) + 1
	_learning_profile["games_played"] = gp_total
	var cur_turn: int = engine.turn_manager.turn_number if (engine and engine.turn_manager) else 1
	_learning_profile["total_turns_simulated"] = int(_learning_profile.get("total_turns_simulated", 0)) + cur_turn
	var weights: Dictionary = _learning_profile.get("weights", {})
	var card_stats: Dictionary = _learning_profile.get("card_stats", {})
	var winner_is_ai: bool = winner_pid > 0 and engine != null and not engine.is_human_seat(winner_pid)
	if winner_is_ai:
		_learning_profile["ai_wins"] = int(_learning_profile.get("ai_wins", 0)) + 1

	var ai_pids: Array[int] = []
	var seat_scores: Dictionary = {}
	var score_sum: float = 0.0
	for pid in [1, 2, 3, 4]:
		if engine != null and engine.is_human_seat(pid):
			continue
		ai_pids.append(pid)
		var t_s: Dictionary = _match_telemetry.get(pid, {})
		var won_s: bool = (pid == winner_pid)
		var elim_s: int = int(t_s.get("eliminated_turn", -1))
		var sc: float = 0.0
		if won_s:
			sc = 1.0
		elif elim_s > 0:
			sc = -0.60 + 0.04 * float(mini(elim_s, 15))
		else:
			var life_rem: int = int(engine.player_life.get(pid, 20)) if engine else 20
			sc = 0.15 + 0.008 * float(clampi(life_rem, 0, 40))
		seat_scores[pid] = sc
		score_sum += sc

	var mean_score: float = (score_sum / float(ai_pids.size())) if not ai_pids.is_empty() else 0.0
	var eff_lr: float = LEARNING_RATE / (1.0 + float(gp_total) * 0.006)

	for pid in ai_pids:
		var t: Dictionary = _match_telemetry.get(pid, {})
		var roles: Dictionary = t.get("roles", {})
		var played: Array = t.get("cards_played", [])
		var won: bool = (pid == winner_pid)
		var adv: float = float(seat_scores.get(pid, 0.0)) - mean_score

		# Update per-card win stats (up to MAX_CARD_STATS, evicting 1-play entries if full)
		for cn in played:
			var c_key := str(cn)
			if not card_stats.has(c_key) and card_stats.size() >= MAX_CARD_STATS:
				for ev_k in card_stats.keys():
					if int((card_stats[ev_k] as Dictionary).get("played", 0)) <= 1:
						card_stats.erase(ev_k)
						break
			if not card_stats.has(c_key) and card_stats.size() >= MAX_CARD_STATS:
				continue
			var cs: Dictionary = card_stats.get(c_key, {"played": 0, "wins": 0})
			cs["played"] = int(cs.get("played", 0)) + 1
			if won:
				cs["wins"] = int(cs.get("wins", 0)) + 1
			card_stats[c_key] = cs

		# Contrastive advantage update: pull weights toward winning deltas & role usage
		if absf(adv) > 0.02:
			var s_deltas: Dictionary = _seat_weight_deltas.get(pid, {})
			for r_key in weights.keys():
				var usage: int = int(roles.get(r_key, 0))
				var d_val: float = float(s_deltas.get(r_key, 0.0))
				var role_sig: float = clampf(float(usage) * 0.28, 0.0, 0.85) if usage > 0 else 0.0
				var grad: float = (d_val * 3.5) + (role_sig * 0.65)
				if absf(grad) > 0.001:
					weights[r_key] = clampf(float(weights[r_key]) + eff_lr * adv * grad, MIN_WEIGHT, MAX_WEIGHT)
			if adv < -0.35:
				if int(roles.get("hold_interaction", 0)) == 0:
					weights["hold_interaction"] = clampf(float(weights["hold_interaction"]) + eff_lr * 0.45, MIN_WEIGHT, MAX_WEIGHT)
				if int(roles.get("early_ramp", 0)) == 0:
					weights["early_ramp"] = clampf(float(weights["early_ramp"]) + eff_lr * 0.35, MIN_WEIGHT, MAX_WEIGHT)

	_learning_profile["weights"] = weights
	_learning_profile["card_stats"] = card_stats
	_save_learning_profile()

func _get_learned_card_bonus(card_name: String) -> float:
	if difficulty == Difficulty.CASUAL:
		return 0.0
	var card_stats: Dictionary = _learning_profile.get("card_stats", {})
	if not card_stats.has(card_name):
		return 0.0
	var cs: Dictionary = card_stats[card_name]
	var gp: int = int(cs.get("played", 0))
	if gp < 2:
		return 0.0
	# Bayesian-smoothed win rate around 4-player 0.25 prior
	var wr: float = (float(cs.get("wins", 0)) + 1.0) / (float(gp) + 4.0)
	return clampf((wr - 0.25) * 28.0, -7.0, 14.0)

# --- PRIORITY & TURN SCHEDULING ---

func should_ai_act_on_priority(pid: int) -> bool:
	if not engine or not engine.game_started or engine.mulligan_phase_active:
		return false
	if engine.is_network_multiplayer() and not engine.network_manager.is_hosting:
		return false
	if engine.is_human_seat(pid):
		return false
	var tm: TurnManager = engine.turn_manager
	if not engine.active_stack.is_empty():
		return _can_ai_respond_to_stack(pid)
	if tm.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_BLOCKERS:
		return _can_ai_cast_combat_instant(pid)
	if tm.current_turn_phase == TurnManager.TurnPhase.END and tm.get_next_player_id(tm.active_player_id) == pid:
		if int(_eot_acted_turn_by_pid.get(pid, -1)) != tm.turn_number:
			return _can_ai_cast_eot_instant(pid)
	if tm.active_player_id != pid:
		return false
	return (
		tm.current_turn_phase == TurnManager.TurnPhase.PRECOMBAT_MAIN
		or tm.current_turn_phase == TurnManager.TurnPhase.POSTCOMBAT_MAIN
		or tm.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS
	)

func schedule_ai_action(pid: int, delay_override: float = -1.0) -> void:
	if not engine or not engine.game_started or engine.mulligan_phase_active:
		return
	if not engine.is_network_multiplayer() and engine.has_method("is_decision_popup_open") and engine.is_decision_popup_open():
		return
	if _is_thinking:
		return
	_is_thinking = true
	var tree := get_tree()
	if tree == null:
		_is_thinking = false
		return
	var cfg_delay: float = clampf(float(engine.action_delay_seconds), 0.5, 5.0) if (engine and "action_delay_seconds" in engine) else 1.0
	var wait_sec: float = delay_override if delay_override > 0.0 else cfg_delay
	if delay_override <= 0.0 and engine and engine.turn_manager:
		var tm_cur: TurnManager = engine.turn_manager
		if not engine.active_stack.is_empty() or tm_cur.current_turn_phase in [TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS, TurnManager.TurnPhase.COMBAT_DECLARE_BLOCKERS, TurnManager.TurnPhase.COMBAT_DAMAGE]:
			wait_sec = minf(5.0, cfg_delay + 0.2)
	tree.create_timer(wait_sec).timeout.connect(func():
		_is_thinking = false
		if not is_instance_valid(engine) or not engine.game_started or engine.mulligan_phase_active: return
		var tm: TurnManager = engine.turn_manager
		if tm.priority_player_id != pid: return
		if engine.has_method("is_decision_popup_open") and engine.is_decision_popup_open():
			schedule_ai_action(pid)
			return
		_execute_ai_step(pid)
	)

func _execute_ai_step(pid: int) -> void:
	if engine and not engine.is_network_multiplayer() and engine.has_method("is_decision_popup_open") and engine.is_decision_popup_open():
		return
	var tm: TurnManager = engine.turn_manager
	if not engine.active_stack.is_empty():
		_run_ai_stack_response(pid)
		tm.pass_priority()
		return
	if tm.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_BLOCKERS and tm.active_player_id != pid:
		_run_ai_combat_instant(pid)
		tm.pass_priority()
		return
	if tm.current_turn_phase == TurnManager.TurnPhase.END and tm.get_next_player_id(tm.active_player_id) == pid:
		_eot_acted_turn_by_pid[pid] = tm.turn_number
		_run_ai_eot_instant(pid)
		tm.pass_priority()
		return
	var took_free_action := false
	match tm.current_turn_phase:
		TurnManager.TurnPhase.PRECOMBAT_MAIN, TurnManager.TurnPhase.POSTCOMBAT_MAIN:
			took_free_action = _run_ai_main_phase(pid)
		TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS:
			_run_ai_attackers(pid)
	if engine.is_network_multiplayer() and engine.network_manager.is_hosting and engine.has_method("sync_network_state"):
		engine.sync_network_state()
	if tm.turn_number != _ai_last_turn_num:
		_ai_last_turn_num = tm.turn_number
		_ai_free_actions_this_turn = 0
	if took_free_action and engine.active_stack.is_empty() and _ai_free_actions_this_turn < 12:
		_ai_free_actions_this_turn += 1
		schedule_ai_action(pid)
	else:
		tm.pass_priority()

# --- BOARD STATE SNAPSHOT ---

func _analyze_board_state(pid: int) -> Dictionary:
	var tm: TurnManager = engine.turn_manager
	var turn_num: int = tm.turn_number if tm else 1
	var my_life: int = int(engine.player_life.get(pid, 40))
	var my_hand: Array = engine.player_hands.get(pid, [])
	var my_board_score := 0.0
	var my_pow := 0
	var my_lands := 0
	var opp_board_scores := {}
	var opp_pows := {}
	var produced_colors := {}

	for l in engine.battlefield_lands:
		if not is_instance_valid(l) or not l.is_on_battlefield: continue
		if engine.get_card_controller_id(l) == pid:
			my_lands += 1
			for ma in OracleParser.parse_mana_abilities(l.card_data, l):
				for col in ma.get("colors", []):
					produced_colors[str(col)] = true

	for p in engine.battlefield_non_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		var p_ctrl: int = engine.get_card_controller_id(p)
		var sc: float = float(_score_permanent_threat(p))
		var pw: int = maxi(0, int(p.dynamic_power)) if MagicRules.is_creature(p.card_data, 0, p) else 0
		if p_ctrl == pid:
			my_board_score += sc
			my_pow += pw
			for ma in OracleParser.parse_mana_abilities(p.card_data, p):
				for col in ma.get("colors", []):
					produced_colors[str(col)] = true
		else:
			opp_board_scores[p_ctrl] = float(opp_board_scores.get(p_ctrl, 0.0)) + sc
			opp_pows[p_ctrl] = int(opp_pows.get(p_ctrl, 0)) + pw

	var max_opp_board := 0.0
	var max_opp_pow := 0
	var leading_opp := -1
	for op_k in opp_board_scores.keys():
		var obs := float(opp_board_scores[op_k])
		if obs > max_opp_board:
			max_opp_board = obs
			leading_opp = int(op_k)
		max_opp_pow = maxi(max_opp_pow, int(opp_pows.get(op_k, 0)))

	var missing_colors := {}
	for hc in my_hand:
		if not is_instance_valid(hc) or MagicRules.is_land(hc.card_data): continue
		var mc := str(hc.card_data.get("mana_cost", ""))
		for c_sym in ["W", "U", "B", "R", "G"]:
			if ("{" + c_sym + "}") in mc and not produced_colors.has(c_sym):
				missing_colors[c_sym] = true

	return {
		"turn_num": turn_num,
		"my_life": my_life,
		"hand_size": my_hand.size(),
		"my_lands": my_lands,
		"my_board_score": my_board_score,
		"my_pow": my_pow,
		"max_opp_board": max_opp_board,
		"max_opp_pow": max_opp_pow,
		"leading_opp": leading_opp,
		"is_behind": max_opp_board > my_board_score * 1.35 + 10.0,
		"is_ahead": my_board_score > max_opp_board * 1.30 + 10.0,
		"untapped_mana": _count_ai_untapped_mana(pid),
		"has_counter": _has_counterspell_in_hand(pid),
		"has_instant_removal": _has_instant_removal_in_hand(pid),
		"missing_colors": missing_colors,
		"produced_colors": produced_colors
	}

# --- STACK INTERACTION (COUNTERSPELLS & PROTECTION) ---

func _can_ai_respond_to_stack(pid: int) -> bool:
	if engine.active_stack.is_empty(): return false
	var top_item = engine.active_stack[-1]
	if not (top_item is Node3D) or not is_instance_valid(top_item): return false
	if engine.get_card_owner_id(top_item) == pid: return false
	var item_id: int = top_item.get_instance_id()
	if _responded_stack_ids.has(item_id): return false
	var top_tgt: Variant = top_item.get_meta("chosen_target") if top_item.has_meta("chosen_target") else null
	var targeting_my_perm: bool = top_tgt is Node3D and is_instance_valid(top_tgt) and engine.get_card_controller_id(top_tgt) == pid
	for card in engine.player_hands.get(pid, []):
		if not is_instance_valid(card): continue
		if not MagicRules.can_cast_at_instant_speed(card.card_data, 0, pid, engine): continue
		var ol := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_lower()
		if "counter target" in ol:
			return true
		if targeting_my_perm and ("hexproof" in ol or "indestructible" in ol or ("exile " in ol and "return" in ol)):
			return true
	return false

func _run_ai_stack_response(pid: int) -> void:
	if engine.active_stack.is_empty(): return
	var top_item = engine.active_stack[-1]
	if not (top_item is Node3D) or not is_instance_valid(top_item): return
	var item_id: int = top_item.get_instance_id()
	_responded_stack_ids[item_id] = true
	if engine.get_card_owner_id(top_item) == pid: return

	var top_ol := str(MagicRules.get_card_attribute(top_item.card_data, "oracle_text", "")).to_lower()
	var top_cmc := float(top_item.card_data.get("cmc", 0.0))
	var top_is_cmd: bool = top_item.has_meta("is_commander") and bool(top_item.get_meta("is_commander"))
	var top_tgt: Variant = top_item.get_meta("chosen_target") if top_item.has_meta("chosen_target") else null
	var targeting_my_perm: bool = top_tgt is Node3D and is_instance_valid(top_tgt) and engine.get_card_controller_id(top_tgt) == pid
	var targeting_my_cmd: bool = targeting_my_perm and (top_tgt as Node3D).has_meta("is_commander") and bool((top_tgt as Node3D).get_meta("is_commander"))
	var targeting_my_valuable: bool = targeting_my_perm and _score_permanent_threat(top_tgt as Node3D) >= 14

	# 1. Try instant protection if opponent is targeting our commander or key permanent
	if targeting_my_cmd or targeting_my_valuable:
		var tgt_node := top_tgt as Node3D
		for card in engine.player_hands.get(pid, []).duplicate():
			if not is_instance_valid(card): continue
			if not MagicRules.can_cast_at_instant_speed(card.card_data, 0, pid, engine): continue
			var ol := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_lower()
			var is_prot: bool = ("hexproof" in ol or "indestructible" in ol or ("exile " in ol and "return" in ol)) and "target" in ol
			if not is_prot: continue
			var req := OracleParser.extract_target_requirement(ol)
			if not MagicRules.is_legal_target(tgt_node, req, pid, card): continue
			var mana_cost := _resolve_ai_cast_cost(card, pid)
			if engine.can_pay_and_drain_cost(mana_cost, pid):
				card.set_meta("chosen_target", tgt_node)
				card.set_meta("target_requirement", req)
				if card.has_method("make_active"): card.make_active(card.card_data)
				_record_ai_decision(pid, "hold_interaction", str(card.card_data.get("name", "")))
				engine.zone_manager.move_to_stack(card)
				return

	# 2. Evaluate counterspell threat threshold
	var spell_threat := top_cmc * 3.0
	if top_is_cmd: spell_threat += 14.0
	if "destroy all" in top_ol or "exile all" in top_ol: spell_threat += 18.0
	if "extra turn" in top_ol or "you win the game" in top_ol: spell_threat += 25.0
	if "search your library" in top_ol or "draw " in top_ol: spell_threat += 8.0
	if targeting_my_cmd or targeting_my_valuable: spell_threat += 14.0

	var threshold := 18.0 if difficulty == Difficulty.CASUAL else (12.0 / _get_weight("removal_patience", pid) if difficulty == Difficulty.TUNED else 9.0 / _get_weight("removal_patience", pid))
	if spell_threat < threshold:
		return

	# Prefer cheapest legal counterspell first
	var counters: Array[Node3D] = []
	for card in engine.player_hands.get(pid, []):
		if not is_instance_valid(card): continue
		var tl := MagicRules.get_card_type_line(card.card_data).to_lower()
		var ol := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_lower()
		if "instant" in tl and "counter target" in ol:
			counters.append(card)
	counters.sort_custom(func(a: Node3D, b: Node3D): return float(a.card_data.get("cmc", 0.0)) < float(b.card_data.get("cmc", 0.0)))

	for card in counters:
		var ol := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_lower()
		var req := OracleParser.extract_target_requirement(ol)
		if not MagicRules.is_legal_target(top_item, req, pid, card): continue
		if MagicRules.is_spell_uncounterable(top_item, engine): continue
		var mana_cost := _resolve_ai_cast_cost(card, pid)
		if engine.can_pay_and_drain_cost(mana_cost, pid):
			card.set_meta("chosen_target", top_item)
			card.set_meta("target_requirement", req)
			if card.has_method("make_active"): card.make_active(card.card_data)
			_record_ai_decision(pid, "hold_interaction", str(card.card_data.get("name", "")))
			engine.zone_manager.move_to_stack(card)
			return

# --- MAIN PHASE DECISION ENGINE ---

func _run_ai_main_phase(pid: int) -> bool:
	if not engine.turn_manager.can_act_sorcery_speed(pid):
		return false
	var ctx := _analyze_board_state(pid)
	var is_precombat: bool = (engine.turn_manager.current_turn_phase == TurnManager.TurnPhase.PRECOMBAT_MAIN)

	# 1. Play best land (fixing missing colors & respecting tapped vs untapped timing)
	if engine.lands_played_this_turn < engine.get_max_lands_per_turn(pid):
		var best_land := _pick_best_ai_land(pid, ctx)
		if best_land != null:
			_play_ai_land(best_land, pid)
			return true

	# 2. Gather and score non-land castable candidates
	var candidates: Array = []
	for card in engine.player_hands.get(pid, []):
		if is_instance_valid(card) and not MagicRules.is_land(card.card_data):
			candidates.append(card)
	for cmd in engine.player_command_zones.get(pid, []):
		if not is_instance_valid(cmd) or cmd.is_on_battlefield: continue
		var is_comp: bool = (cmd.has_meta("is_companion") and bool(cmd.get_meta("is_companion"))) or (not cmd.has_meta("is_commander") and "parsed_abilities" in cmd and not str(cmd.parsed_abilities.get("companion_text", "")).is_empty())
		if is_comp:
			if engine.has_method("activate_companion_special_action") and not bool(engine.player_companion_used.get(pid, false)) and engine.turn_manager.can_act_sorcery_speed(pid) and int(ctx.get("untapped_mana", 0)) >= 3:
				engine.activate_companion_special_action(cmd, pid)
		else:
			candidates.append(cmd)

	candidates.sort_custom(func(a: Node3D, b: Node3D): return _score_ai_cast_weighted(a, pid, ctx, is_precombat) > _score_ai_cast_weighted(b, pid, ctx, is_precombat))

	var hold_mana_reserve := 0
	if not is_precombat and difficulty >= Difficulty.TUNED and (bool(ctx["has_counter"]) or bool(ctx["has_instant_removal"])):
		hold_mana_reserve = int(roundf(2.0 * _get_weight("hold_interaction", pid)))

	var untapped_mana: int = int(ctx["untapped_mana"])
	for card in candidates:
		var sc: float = _score_ai_cast_weighted(card, pid, ctx, is_precombat)
		if sc <= -50.0:
			continue
		var type_line := MagicRules.get_card_type_line(card.card_data).to_lower()
		var oracle_lower := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_lower()
		var card_cmc: int = int(card.card_data.get("cmc", 0))

		# Hold instant-speed spells (removal, draw, flash) for EOT or combat unless it's a precombat buff/combat trick
		if "instant" in type_line and difficulty >= Difficulty.TUNED:
			var is_precombat_buff: bool = is_precombat and ("+" in oracle_lower and "until end of turn" in oracle_lower)
			if not is_precombat_buff and sc < 70.0:
				continue

		# Leave mana open for held interaction unless this spell is high-impact
		if hold_mana_reserve > 0 and sc < 55.0 and (untapped_mana - card_cmc) < hold_mana_reserve:
			continue

		var is_wipe: bool = "destroy all creatures" in oracle_lower or "exile all creatures" in oracle_lower or "all creatures get -" in oracle_lower
		if is_wipe and difficulty != Difficulty.CASUAL:
			var wipe_thresh: float = 1.25 / _get_weight("board_wipe_patience", pid)
			if float(ctx["my_board_score"]) * wipe_thresh >= float(ctx["max_opp_board"]):
				continue

		if "instant" in type_line and not MagicRules.can_cast_at_instant_speed(card.card_data, 0, pid, engine):
			continue

		if ("sorcery" in type_line or "instant" in type_line or "aura" in type_line) and ("target" in oracle_lower or "aura" in type_line):
			var tgt: Variant = pick_ai_target(pid, oracle_lower, card)
			if tgt == null: continue
			card.set_meta("chosen_target", tgt)
			if "target" in oracle_lower:
				var reqs_ai := OracleParser.extract_target_requirements(oracle_lower)
				card.set_meta("target_requirement", reqs_ai[0] if not reqs_ai.is_empty() else "")
				if reqs_ai.size() >= 2:
					card.set_meta("target_requirements", reqs_ai)
		elif not ("sorcery" in type_line or "creature" in type_line or "artifact" in type_line or "enchantment" in type_line or "planeswalker" in type_line or ("instant" in type_line and MagicRules.can_cast_at_instant_speed(card.card_data, 0, pid, engine))):
			continue

		var is_cmd_cast: bool = card in engine.player_command_zones.get(pid, [])
		var mana_cost := _resolve_ai_cast_cost(card, pid, is_cmd_cast)
		if mana_cost == "__UNPAYABLE__":
			if not is_cmd_cast and "parsed_abilities" in card:
				var pa_sp: Dictionary = card.parsed_abilities
				var sp_n: int = int(pa_sp.get("suspend_count", 0))
				var sp_c: String = str(pa_sp.get("suspend_cost", ""))
				if sp_n > 0 and not sp_c.is_empty() and engine.can_pay_and_drain_cost(sp_c, pid, {"type_line": type_line, "is_activated": false}):
					engine.player_hands.get(pid, []).erase(card)
					engine.zone_manager.update_opponent_hand_positions(pid, true)
					card.set_meta("suspended", true)
					if card.has_method("modify_named_counter"):
						card.modify_named_counter("time", sp_n)
					if card.has_method("make_active"):
						card.make_active(card.card_data)
					engine.zone_manager.move_to_exile(card)
					return false
			continue
		if mana_cost == "__INVALID_X__":
			continue
		if engine.can_pay_and_drain_cost(mana_cost, pid, {"type_line": type_line, "is_commander": is_cmd_cast, "is_activated": false}):
			if card.has_method("make_active"):
				card.make_active(card.card_data)
			if is_cmd_cast:
				engine.commander_cast_counts[card] = int(engine.commander_cast_counts.get(card, 0)) + 1
				if engine.zone_manager: engine.zone_manager.update_commander_tax_counter()
				_record_ai_decision(pid, "commander_tempo", str(card.card_data.get("name", "")))
			elif int(ctx["turn_num"]) <= 4 and _is_ramp_spell(type_line, oracle_lower):
				_record_ai_decision(pid, "early_ramp", str(card.card_data.get("name", "")))
			elif "draw " in oracle_lower:
				_record_ai_decision(pid, "card_draw", str(card.card_data.get("name", "")))
			elif is_wipe:
				_record_ai_decision(pid, "board_wipe_patience", str(card.card_data.get("name", "")))
			else:
				_record_ai_decision(pid, "", str(card.card_data.get("name", "")))
			engine.zone_manager.move_to_stack(card)
			return false

	if not is_precombat and hold_mana_reserve > 0 and untapped_mana >= hold_mana_reserve:
		_record_ai_decision(pid, "hold_interaction")

	# 3. Activate Planeswalker loyalty & card-draw/utility abilities, then equip
	if engine.active_stack.is_empty():
		_activate_ai_planeswalkers_and_abilities(pid)
		_equip_ai_equipment(pid)
	return false

func _resolve_ai_cast_cost(card: Node3D, pid: int, is_cmd: bool = false) -> String:
	var alt_opts := ContinuousEffectsEngine.get_alternative_cast_options(card.card_data, pid, engine.battlefield_lands, engine.battlefield_non_lands, not is_cmd)
	for ao in alt_opts:
		if str(ao.get("cost", "")) == "{0}":
			var inc_a := ContinuousEffectsEngine.get_cost_increase(card.card_data, pid, engine.battlefield_lands, engine.battlefield_non_lands) + (int(engine.commander_cast_counts.get(card, 0)) * 2 if is_cmd else 0)
			return "{0}" if inc_a <= 0 else ("{%d}" % inc_a)
	var raw_cost: String = engine.get_taxed_mana_cost(card) if is_cmd else str(card.card_data.get("mana_cost", ""))
	if raw_cost.strip_edges().is_empty():
		return "__UNPAYABLE__"
	var red := ContinuousEffectsEngine.get_cost_reduction(card.card_data, pid, engine.battlefield_lands, engine.battlefield_non_lands)
	var mana_cost := ContinuousEffectsEngine.apply_cost_reduction(raw_cost, red)
	var x_count := OracleParser.count_x_in_mana_cost(mana_cost)
	if x_count > 0:
		var max_x: int = engine.get_max_available_x(mana_cost, pid)
		if max_x <= 0:
			return "__INVALID_X__"
		card.set_meta("chosen_x", max_x)
		mana_cost = mana_cost.replace("{X}", "").replace("{x}", "")
		if max_x * x_count > 0:
			mana_cost = "{%d}%s" % [max_x * x_count, mana_cost]
	return mana_cost

func _is_ramp_spell(type_line: String, oracle_lower: String) -> bool:
	if "artifact" in type_line and "add " in oracle_lower:
		return true
	if ("creature" in type_line) and ("{t}: add " in oracle_lower):
		return true
	if "search your library" in oracle_lower and "land" in oracle_lower and "onto the battlefield" in oracle_lower:
		return true
	return false

func _score_ai_cast_weighted(card: Node3D, pid: int, ctx: Dictionary, is_precombat: bool) -> float:
	var tl := MagicRules.get_card_type_line(card.card_data).to_lower()
	var ol := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_lower()
	var cmc := float(card.card_data.get("cmc", 0.0))
	var turn_num: int = int(ctx["turn_num"])
	var untapped_mana: int = int(ctx["untapped_mana"])
	var hand_size: int = int(ctx["hand_size"])
	var is_cmd: bool = card in engine.player_command_zones.get(pid, [])
	var score := 12.0

	# Learned card bonus from prior games
	score += _get_learned_card_bonus(str(card.card_data.get("name", "")))

	# Mana curve efficiency: reward spending most available mana cleanly
	if cmc > 0.0 and cmc <= float(untapped_mana):
		var ratio := cmc / maxf(1.0, float(untapped_mana))
		score += ratio * 16.0

	# Ramp priority: huge early, mana rocks sequenced first pre-combat to unlock extra mana
	if _is_ramp_spell(tl, ol):
		var ramp_base := 38.0 if turn_num <= 3 else (24.0 if turn_num <= 5 else 6.0)
		if cmc <= 2.0: ramp_base += 10.0
		if is_precombat and "artifact" in tl and float(untapped_mana) >= cmc + 1.0:
			ramp_base += 14.0
		score += ramp_base * _get_weight("early_ramp", pid)

	# Card draw / engines: scales up when hand is small
	if "draw " in ol or "whenever " in ol and "draw" in ol:
		var draw_base := 34.0 if hand_size <= 3 else 20.0
		score += draw_base * _get_weight("card_draw", pid)

	# Commander timing: strong tempo, but respect tax and open mana
	if is_cmd:
		var tax: int = int(engine.commander_cast_counts.get(card, 0)) * 2
		var cmd_score := (32.0 - float(tax) * 4.0) * _get_weight("commander_tempo", pid)
		if bool(ctx["is_behind"]): cmd_score += 10.0
		score += cmd_score

	# Board wipes: huge when behind, suppressed when ahead
	var is_wipe: bool = "destroy all creatures" in ol or "exile all creatures" in ol or "all creatures get -" in ol
	if is_wipe:
		if bool(ctx["is_behind"]):
			score += 55.0 * _get_weight("board_wipe_patience", pid)
		elif bool(ctx["is_ahead"]):
			score -= 80.0

	# Spot removal / interaction
	if ("destroy target" in ol or "exile target" in ol) and not is_wipe:
		score += (26.0 if bool(ctx["is_behind"]) else 14.0) * _get_weight("removal_patience", pid)

	# Permanent types
	if "planeswalker" in tl: score += 24.0
	if "creature" in tl:
		score += 18.0
		if "haste" in ol or "enters" in ol: score += 8.0
	if "equipment" in tl: score += 18.0

	# Pre-combat vs Post-combat sequencing
	if is_precombat:
		var helps_this_combat: bool = ("haste" in ol) or ("all creatures you control get" in ol) or ("other " in ol and "get +" in ol) or ("unblockable" in ol) or ("trample" in ol)
		if helps_this_combat:
			score += 22.0
		elif not _is_ramp_spell(tl, ol) and not is_wipe:
			# Hold non-haste creatures, draw, and slow spells for postcombat main
			score -= 22.0
	else:
		if "creature" in tl or "planeswalker" in tl:
			score += 10.0

	# Synergy bonuses
	if "proliferate" in ol:
		for p in engine.battlefield_non_lands:
			if is_instance_valid(p) and engine.get_card_controller_id(p) == pid:
				if ("counter_amount" in p and int(p.counter_amount) > 0) or MagicRules.is_planeswalker(p.card_data):
					score += 20.0; break
	if "exile " in ol and "return it" in ol and "battlefield" in ol:
		for p in engine.battlefield_non_lands:
			if is_instance_valid(p) and engine.get_card_controller_id(p) == pid and "enters" in str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower():
				score += 18.0; break

	return score

func _pick_best_ai_land(pid: int, ctx: Dictionary) -> Node3D:
	var lands_in_hand: Array[Node3D] = []
	for card in engine.player_hands.get(pid, []):
		if is_instance_valid(card) and MagicRules.is_land(card.card_data):
			lands_in_hand.append(card)
	if lands_in_hand.is_empty():
		return null

	var missing_colors: Dictionary = ctx.get("missing_colors", {})
	var best_land: Node3D = lands_in_hand[0]
	var best_sc := -999.0
	var untapped_mana: int = int(ctx["untapped_mana"])

	# Check if +1 untapped mana unlocks a castable spell right now
	var needs_untapped_now := false
	for hc in engine.player_hands.get(pid, []):
		if not is_instance_valid(hc) or MagicRules.is_land(hc.card_data): continue
		var cmc := int(hc.card_data.get("cmc", 0))
		if cmc == untapped_mana + 1:
			needs_untapped_now = true
			break

	for l in lands_in_hand:
		var sc := 0.0
		var ol := str(MagicRules.get_card_attribute(l.card_data, "oracle_text", "")).to_lower()
		var enters_tapped: bool = ("enters tapped" in ol or "enters the battlefield tapped" in ol) and not ("unless" in ol or "pay 2 life" in ol)
		if enters_tapped:
			sc += -12.0 if needs_untapped_now else 14.0
		else:
			sc += 18.0 if needs_untapped_now else 4.0

		for ma in OracleParser.parse_mana_abilities(l.card_data, l):
			var cols: Array = ma.get("colors", [])
			for col in cols:
				if missing_colors.has(str(col)):
					sc += 28.0
			if cols.size() >= 3:
				sc += 10.0

		if sc > best_sc:
			best_sc = sc
			best_land = l
	return best_land

func _equip_ai_equipment(pid: int) -> void:
	var my_creatures: Array[Node3D] = []
	var unattached_equip: Array[Node3D] = []
	for c in engine.battlefield_non_lands:
		if not is_instance_valid(c) or not c.is_on_battlefield: continue
		if engine.get_card_owner_id(c) != pid: continue
		var tl := MagicRules.get_card_type_line(c.card_data).to_lower()
		if MagicRules.is_creature(c.card_data, 0, c):
			my_creatures.append(c)
		elif "equipment" in tl and c.get("attached_to") == null:
			unattached_equip.append(c)
	if my_creatures.is_empty() or unattached_equip.is_empty(): return
	my_creatures.sort_custom(func(a: Node3D, b: Node3D):
		var sa: int = int(a.dynamic_power) + (6 if (a.has_method("has_keyword") and (bool(a.has_keyword("flying")) or bool(a.has_keyword("trample")))) else 0)
		var sb: int = int(b.dynamic_power) + (6 if (b.has_method("has_keyword") and (bool(b.has_keyword("flying")) or bool(b.has_keyword("trample")))) else 0)
		return sa > sb
	)
	var host := my_creatures[0]
	for eq in unattached_equip:
		var equip_cost: String = engine.parse_equip_cost(str(eq.card_data.get("oracle_text", "")))
		if equip_cost.is_empty(): equip_cost = "{1}"
		if engine.can_pay_and_drain_cost(equip_cost, pid):
			engine.zone_manager.attach_card_to_creature(eq, host, false)

func _play_ai_land(card_node: Node3D, pid: int) -> void:
	engine.lands_played_this_turn += 1
	engine.land_played_this_turn = (engine.lands_played_this_turn >= engine.get_max_lands_per_turn(pid))
	var opp_hand: Array = engine.player_hands.get(pid, [])
	opp_hand.erase(card_node)
	engine.zone_manager.update_opponent_hand_positions(pid, true)

	if card_node.has_method("make_active"):
		card_node.make_active(card_node.card_data)
	card_node.rotation = Vector3.ZERO
	engine.connect_card_signals(card_node)

	var lands_anc: Node3D = engine.player_stations[pid]["lands_anchor"]
	var gt := card_node.global_transform
	card_node.reparent(lands_anc, true)
	card_node.global_transform = gt

	card_node.is_on_battlefield = true
	if card_node.collision_shape: card_node.collision_shape.disabled = false
	engine._apply_etb_tapped_replacement(card_node, 0)

	engine.battlefield_lands.append(card_node)
	if _get_eb(): _get_eb().notify_etb(card_node, "Hand")
	engine.check_and_queue_triggers("ETB", card_node)
	engine.zone_manager.update_battlefield_positions(true)
	engine.run_state_based_actions()

# --- COMBAT: ATTACKING & BLOCKING ---

func _run_ai_attackers(pid: int) -> void:
	var target_pid := _pick_target_opponent(pid)
	if target_pid <= 0 or target_pid == pid: return

	var eligible_atks: Array[Node3D] = []
	for card in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(card) or not card.is_on_battlefield: continue
		if engine.get_card_controller_id(card) != pid: continue
		if not MagicRules.is_creature(card.card_data, 0, card): continue
		if card.is_tapped: continue
		var has_haste: bool = card.has_method("has_keyword") and bool(card.has_keyword("haste"))
		if card.has_summoning_sickness and not has_haste: continue
		if not CombatManager.can_creature_attack_with_ascend(card, pid, engine): continue
		if CombatManager.is_creature_cant_attack(card): continue
		if card.has_method("has_keyword") and bool(card.has_keyword("defender")): continue
		if int(card.dynamic_power) <= 0: continue
		eligible_atks.append(card)
	if eligible_atks.is_empty(): return

	# 1. Check lethal alpha-strike (life or 21 commander damage) against any opponent
	var alpha_lethal := false
	for cand_pid in [1, 2, 3, 4]:
		if cand_pid == pid: continue
		if engine.has_method("is_player_eliminated") and engine.is_player_eliminated(cand_pid): continue
		var opp_life: int = int(engine.player_life.get(cand_pid, 0))
		if opp_life <= 0: continue
		var cand_blks: Array[Node3D] = []
		for bc in engine.battlefield_non_lands:
			if is_instance_valid(bc) and bc.is_on_battlefield and engine.get_card_controller_id(bc) == cand_pid and MagicRules.is_creature(bc.card_data, 0, bc) and not bc.is_tapped:
				cand_blks.append(bc)
		var guaranteed_dmg := 0
		var rem_block_tou := 0
		for bc in cand_blks: rem_block_tou += maxi(0, int(bc.dynamic_toughness))
		var cmd_lethal := false
		for atk in eligible_atks:
			var any_can_blk := false
			for bc in cand_blks:
				if CombatManager.can_creature_block(atk, bc): any_can_blk = true; break
			var dmg_here := 0
			if not any_can_blk:
				dmg_here = int(atk.dynamic_power)
			elif atk.has_method("has_keyword") and bool(atk.has_keyword("trample")):
				var absorb: int = mini(cand_blks.size(), rem_block_tou) if bool(atk.has_keyword("deathtouch")) else rem_block_tou
				dmg_here = maxi(0, int(atk.dynamic_power) - absorb)
			guaranteed_dmg += dmg_here
			if atk.has_meta("is_commander") and bool(atk.get_meta("is_commander")):
				var cur_cmd: int = int(engine.commander_damage.get(cand_pid, {}).get(atk, 0))
				if cur_cmd + dmg_here >= 21:
					cmd_lethal = true
		if guaranteed_dmg >= opp_life or cmd_lethal:
			target_pid = cand_pid
			alpha_lethal = true
			break

	var opp_blockers: Array[Node3D] = []
	for c in engine.battlefield_non_lands:
		if is_instance_valid(c) and c.is_on_battlefield and engine.get_card_controller_id(c) == target_pid and MagicRules.is_creature(c.card_data, 0, c) and not c.is_tapped:
			opp_blockers.append(c)

	# 2. Estimate crackback threat from opponents if we tap out
	var my_life: int = int(engine.player_life.get(pid, 40))
	var max_crackback := 0
	for op_id in [1, 2, 3, 4]:
		if op_id == pid: continue
		if engine.has_method("is_player_eliminated") and engine.is_player_eliminated(op_id): continue
		var op_pw := 0
		for oc in engine.battlefield_non_lands:
			if is_instance_valid(oc) and oc.is_on_battlefield and engine.get_card_controller_id(oc) == op_id and MagicRules.is_creature(oc.card_data, 0, oc):
				var has_haste_o: bool = oc.has_method("has_keyword") and bool(oc.has_keyword("haste"))
				if not oc.has_summoning_sickness or has_haste_o:
					op_pw += maxi(0, int(oc.dynamic_power))
		max_crackback = maxi(max_crackback, op_pw)

	var need_defenders: bool = (not alpha_lethal) and (difficulty >= Difficulty.TUNED) and (float(max_crackback) * (1.0 / _get_weight("aggression", pid)) >= float(my_life) * 0.65)
	# Sort so vigilance/evasion/high-power attack first, leaving utility/defensive creatures back if needed
	eligible_atks.sort_custom(func(a: Node3D, b: Node3D):
		var sa := int(a.dynamic_power) + (12 if (a.has_method("has_keyword") and bool(a.has_keyword("vigilance"))) else 0) + (8 if (a.has_method("has_keyword") and bool(a.has_keyword("flying"))) else 0)
		var sb := int(b.dynamic_power) + (12 if (b.has_method("has_keyword") and bool(b.has_keyword("vigilance"))) else 0) + (8 if (b.has_method("has_keyword") and bool(b.has_keyword("flying"))) else 0)
		return sa > sb
	)

	var non_vig_attackers := 0
	var max_non_vig: int = maxi(1, eligible_atks.size() - 1) if need_defenders else eligible_atks.size()
	var declared_any := false

	for card in eligible_atks:
		var has_vigilance: bool = card.has_method("has_keyword") and bool(card.has_keyword("vigilance"))
		if need_defenders and not has_vigilance and non_vig_attackers >= max_non_vig:
			continue
		if not alpha_lethal:
			var is_indestr: bool = card.has_method("has_keyword") and bool(card.has_keyword("indestructible"))
			var is_dt: bool = card.has_method("has_keyword") and bool(card.has_keyword("deathtouch"))
			var is_ll: bool = card.has_method("has_keyword") and bool(card.has_keyword("lifelink"))
			var can_be_eaten_free := false
			var will_trade_down := false
			var atk_val: int = _score_permanent_threat(card)
			if not is_indestr and not is_dt:
				for blk in opp_blockers:
					if not CombatManager.can_creature_block(card, blk): continue
					var outcome := CombatManager._compute_combat_outcome(card, blk)
					if bool(outcome["atk_dies"]) and not bool(outcome["blk_dies"]):
						can_be_eaten_free = true
						break
					if bool(outcome["atk_dies"]) and bool(outcome["blk_dies"]) and atk_val > _score_permanent_threat(blk) + 8:
						will_trade_down = true
			if can_be_eaten_free: continue
			if will_trade_down and difficulty >= Difficulty.TUNED and not is_ll: continue

		var atk_pid: int = target_pid
		var goad_src: int = int(card.get("goaded_by_player_id")) if "goaded_by_player_id" in card else 0
		if goad_src > 0 and atk_pid == goad_src:
			for cand_g in [1, 2, 3, 4]:
				if cand_g != pid and cand_g != goad_src and not engine.is_player_eliminated(cand_g):
					atk_pid = cand_g; break
		if engine.combat_manager and engine.combat_manager.has_method("_get_attack_tax_for_defender"):
			var ai_tax: int = engine.combat_manager._get_attack_tax_for_defender(atk_pid)
			if ai_tax > 0 and not engine.can_pay_and_drain_cost("{%d}" % ai_tax, pid):
				continue
		card.set("is_attacking", true)
		var chosen_battle: Node3D = null
		for p_b in engine.battlefield_non_lands:
			if not is_instance_valid(p_b) or not p_b.is_on_battlefield: continue
			if MagicRules.is_battle(p_b.card_data):
				var b_prot: int = int(p_b.get_meta("battle_protector_id")) if p_b.has_meta("battle_protector_id") else engine.get_card_controller_id(p_b)
				if b_prot != pid and not engine.is_player_eliminated(b_prot):
					chosen_battle = p_b
					break
		if chosen_battle != null and engine.combat_manager and engine.combat_manager.assign_attacker_target(card, chosen_battle):
			pass
		else:
			card.set("attacking_target_player_id", atk_pid)
		if card.has_method("set_combat_status"):
			card.set_combat_status("ATK -> %s" % engine.get_player_display_name(target_pid))
		if not has_vigilance and not card.is_tapped:
			card.toggle_tap()
			non_vig_attackers += 1
		if _get_eb(): _get_eb().combat_declared.emit(card, target_pid)
		declared_any = true

	if declared_any:
		_record_ai_decision(pid, "aggression")
		engine.zone_manager.update_battlefield_positions(true)

func assign_ai_blockers() -> void:
	if engine.is_network_multiplayer() and not engine.network_manager.is_hosting:
		return
	var any_assigned := false
	var active_pid: int = engine.turn_manager.active_player_id
	for pid in [1, 2, 3, 4]:
		if pid == active_pid or engine.is_human_seat(pid): continue

		var incoming: Array[Node3D] = []
		for card in engine.battlefield_non_lands:
			if is_instance_valid(card) and bool(card.get("is_attacking")) and int(card.get("attacking_target_player_id")) == pid:
				incoming.append(card)
		if incoming.is_empty(): continue
		incoming.sort_custom(func(a: Node3D, b: Node3D): return int(a.dynamic_power) > int(b.dynamic_power))

		var defenders: Array[Node3D] = []
		for card in engine.battlefield_non_lands:
			if not is_instance_valid(card) or not card.is_on_battlefield: continue
			if engine.get_card_owner_id(card) != pid: continue
			if not MagicRules.is_creature(card.card_data, 0, card) or card.is_tapped or bool(card.get("is_blocking")) or CombatManager.is_creature_cant_block(card): continue
			var mb_v: Variant = card.get_meta("must_block_attacker") if card.has_meta("must_block_attacker") else null
			if mb_v is Node3D and is_instance_valid(mb_v) and (mb_v as Node3D) in incoming and CombatManager.can_creature_block(mb_v as Node3D, card):
				card.set("is_blocking", true)
				card.set("blocking_target_creature", mb_v)
				if card.has_method("set_combat_status"): card.set_combat_status("BLK (Provoked)")
				any_assigned = true
				continue
			defenders.append(card)

		var my_life: int = int(engine.player_life.get(pid, 40))
		for atk in incoming:
			var atk_menace: bool = atk.has_method("has_keyword") and bool(atk.has_keyword("menace"))
			var valid_defs: Array[Node3D] = []
			for d in defenders:
				if CombatManager.can_creature_block(atk, d):
					valid_defs.append(d)

			var needed := 2 if atk_menace else 1
			if valid_defs.size() < needed: continue

			var is_cmd_lethal := false
			if atk.has_meta("is_commander") and bool(atk.get_meta("is_commander")):
				var cur_cmd: int = int(engine.commander_damage.get(pid, {}).get(atk, 0))
				if cur_cmd + int(atk.dynamic_power) >= 21:
					is_cmd_lethal = true

			valid_defs.sort_custom(func(a: Node3D, b: Node3D):
				return _score_blocker(atk, a, my_life, is_cmd_lethal) > _score_blocker(atk, b, my_life, is_cmd_lethal)
			)
			var chosen_blks: Array[Node3D] = []
			if _score_blocker(atk, valid_defs[0], my_life, is_cmd_lethal) > 0:
				for i in range(needed): chosen_blks.append(valid_defs[i])
			elif valid_defs.size() >= 2 and not (atk.has_method("has_keyword") and bool(atk.has_keyword("indestructible"))) and (int(atk.dynamic_power) >= 4 or my_life <= 15 or is_cmd_lethal):
				var gang_pow := int(valid_defs[0].dynamic_power) + int(valid_defs[1].dynamic_power)
				if gang_pow >= int(atk.dynamic_toughness):
					chosen_blks.append(valid_defs[0])
					chosen_blks.append(valid_defs[1])
			if chosen_blks.is_empty(): continue

			for blk in chosen_blks:
				defenders.erase(blk)
				blk.set("is_blocking", true)
				blk.set("blocking_target_creature", atk)
				if blk.has_method("set_combat_status"):
					blk.set_combat_status(CombatManager.get_combat_badge_tag(atk, blk))
				if _get_eb(): _get_eb().blocker_declared.emit(blk, atk)
				any_assigned = true
	if any_assigned and engine.is_network_multiplayer() and engine.network_manager.is_hosting and engine.has_method("sync_network_state"):
		engine.sync_network_state()

func _score_blocker(atk: Node3D, blk: Node3D, my_life: int, is_cmd_lethal: bool = false) -> int:
	var res := CombatManager._compute_combat_outcome(atk, blk)
	var atk_dies := bool(res["atk_dies"])
	var blk_dies := bool(res["blk_dies"])
	var is_cmd := blk.has_meta("is_commander") and bool(blk.get_meta("is_commander"))
	var atk_pow: int = int(res["atk_pow"])
	var atk_val: int = _score_permanent_threat(atk)
	var blk_val: int = _score_permanent_threat(blk)
	var is_token := bool(blk.get("is_token"))

	if atk_dies and not blk_dies:
		return 110 + atk_val
	if atk_dies and blk_dies:
		if is_cmd and not is_cmd_lethal and atk_pow < my_life and atk_val < blk_val:
			return 5
		return 65 + (atk_val - blk_val)
	if is_cmd_lethal or atk_pow >= my_life or atk_pow >= int(my_life * 0.25):
		if is_token: return 45
		return 25 if not is_cmd else 8
	return -10

func _pick_target_opponent(my_pid: int) -> int:
	var best_pid := -1
	var best_score := -99999
	for pid in [1, 2, 3, 4]:
		if pid == my_pid: continue
		if engine.has_method("is_player_eliminated") and engine.is_player_eliminated(pid): continue
		var life_val: int = int(engine.player_life.get(pid, 0))
		if life_val <= 0: continue
		if difficulty == Difficulty.CASUAL:
			if life_val > best_score:
				best_score = life_val
				best_pid = pid
			continue

		var threat := int(life_val * 0.25)
		threat += engine.player_hands.get(pid, []).size() * 2
		if life_val <= 15: threat += 18
		for perm in engine.battlefield_non_lands:
			if not is_instance_valid(perm) or not perm.is_on_battlefield: continue
			if engine.get_card_owner_id(perm) != pid: continue
			if MagicRules.is_creature(perm.card_data, 0, perm):
				threat += maxi(0, int(perm.dynamic_power)) * 3
			var ol := str(MagicRules.get_card_attribute(perm.card_data, "oracle_text", "")).to_lower()
			if "draw " in ol or MagicRules.is_planeswalker(perm.card_data):
				threat += 6
		var my_cmd_dmg: Dictionary = engine.commander_damage.get(my_pid, {})
		for cmd_c in my_cmd_dmg.keys():
			if is_instance_valid(cmd_c) and engine.get_card_owner_id(cmd_c) == pid:
				threat += int(my_cmd_dmg[cmd_c]) * 2
		if threat > best_score:
			best_score = threat
			best_pid = pid
	return best_pid

# --- ACTIVATED & PLANESWALKER ABILITIES ---

func _activate_ai_planeswalkers_and_abilities(pid: int) -> void:
	for card in engine.battlefield_non_lands.duplicate():
		if not is_instance_valid(card) or not card.is_on_battlefield: continue
		if engine.get_card_owner_id(card) != pid: continue
		var pa: Dictionary = card.parsed_abilities if "parsed_abilities" in card else {}

		if MagicRules.is_planeswalker(card.card_data) and "loyalty_activated_this_turn" in card and not bool(card.loyalty_activated_this_turn):
			var l_abs: Array = pa.get("loyalty_abilities", []).duplicate()
			for p_gr in engine.battlefield_non_lands + engine.battlefield_lands:
				if is_instance_valid(p_gr) and engine.get_card_controller_id(p_gr) == pid:
					var g_ol := str(MagicRules.get_card_attribute(p_gr.card_data, "oracle_text", ""))
					if "planeswalkers you control have" in g_ol.to_lower():
						var g_pa := OracleParser.parse_oracle_text(g_ol)
						l_abs.append_array(g_pa.get("granted_loyalty_abilities", []))
			var cur_loy: int = card.get_named_counter("loyalty") if card.has_method("get_named_counter") else 0
			var hand_cnt: int = (engine.player_hands.get(pid, []) as Array).size()
			var chosen_ab: Dictionary = {}
			var chosen_delta := -99
			for lab in l_abs:
				var d_str: String = str(lab.get("delta_str", "0"))
				if "X" in d_str.to_upper(): continue
				var delta: int = d_str.to_int()
				if delta < 0 and cur_loy + delta < 0: continue
				var eff_l_pw := str(lab.get("effect_raw", "")).to_lower()
				if "draw" in eff_l_pw and delta < 0 and cur_loy + delta >= 0 and hand_cnt <= 4:
					chosen_ab = lab; chosen_delta = delta; break
				if chosen_ab.is_empty() or (delta < 0 and abs(delta) >= 5 and cur_loy + delta >= 0) or (delta > chosen_delta):
					chosen_ab = lab
					chosen_delta = delta
			if not chosen_ab.is_empty():
				card.modify_named_counter("loyalty", chosen_delta)
				card.loyalty_activated_this_turn = true
				var eff_l := str(chosen_ab.get("effect_raw", "")).to_lower()
				var tgt: Variant = pick_ai_target(pid, eff_l) if "target" in eff_l else null
				engine._finalize_push_ability_to_stack(card, chosen_ab, "Loyalty", tgt)
				return

		if engine.has_method("is_split_second_on_stack") and engine.is_split_second_on_stack():
			continue
		for ab in pa.get("activated_abilities", []):
			var cost_raw := str(ab.get("cost_raw", ""))
			var eff_raw := str(ab.get("effect_raw", ""))
			var eff_l := eff_raw.to_lower()
			var restr_ai := MagicRules.can_activate_ability_restrictions(card, ab, pid, engine)
			if not bool(restr_ai.get("allowed", true)): continue
			if "add " in eff_l or "sacrifice" in cost_raw.to_lower(): continue
			if "exiled with" in eff_l or "exiled with" in cost_raw.to_lower():
				var linked: Array = card.get_meta("linked_exiled_cards") if card.has_meta("linked_exiled_cards") else []
				if linked.is_empty(): continue
			var is_class_lvl := bool(ab.get("is_class_level_up", false))
			if not is_class_lvl and not ("draw " in eff_l or "create " in eff_l or "scry " in eff_l): continue
			var needs_tap := "{T}" in cost_raw.to_upper()
			if needs_tap and (card.is_tapped or (MagicRules.is_creature(card.card_data, 0, card) and card.has_summoning_sickness)): continue
			var m_cost := ""
			for m in engine.MANA_COST_REGEX.search_all(cost_raw):
				var sym: String = str(m.get_string(1)).to_upper()
				if sym != "T" and sym != "Q": m_cost += "{" + sym + "}"
			var ab_red := ContinuousEffectsEngine.get_activated_ability_cost_reduction(card, pid, engine.battlefield_lands, engine.battlefield_non_lands)
			if ab_red > 0 and not m_cost.is_empty():
				m_cost = ContinuousEffectsEngine.apply_activated_cost_reduction(m_cost, ab_red)
			if not m_cost.is_empty() and not engine.can_pay_and_drain_cost(m_cost, pid, {"is_activated": true}): continue
			if needs_tap: card.toggle_tap()
			var tgt: Variant = pick_ai_target(pid, eff_l) if "target" in eff_l else null
			engine._finalize_push_ability_to_stack(card, ab, "Activated", tgt)
			return

# --- TARGETING & LIBRARY TUTOR SELECTION ---

func pick_ai_library_card(pid: int, matches: Array, effect_lower: String) -> Node3D:
	if matches.is_empty():
		return null
	if matches.size() == 1 or difficulty == Difficulty.CASUAL:
		return matches[0]
	var ctx := _analyze_board_state(pid)
	var missing_colors: Dictionary = ctx.get("missing_colors", {})
	var best_card: Node3D = matches[0]
	var best_sc := -9999.0

	for c in matches:
		if not is_instance_valid(c): continue
		var sc := 0.0
		var tl := MagicRules.get_card_type_line(c.card_data).to_lower()
		var ol := str(MagicRules.get_card_attribute(c.card_data, "oracle_text", "")).to_lower()
		var cmc := float(c.card_data.get("cmc", 0.0))
		sc += _get_learned_card_bonus(str(c.card_data.get("name", "")))

		if "land" in tl:
			if int(ctx["my_lands"]) < 4: sc += 25.0
			for ma in OracleParser.parse_mana_abilities(c.card_data, c):
				for col in ma.get("colors", []):
					if missing_colors.has(str(col)): sc += 20.0
		else:
			if bool(ctx["is_behind"]) and ("destroy all" in ol or "exile all" in ol):
				sc += 45.0
			if bool(ctx["is_behind"]) and ("destroy target" in ol or "exile target" in ol):
				sc += 30.0
			if int(ctx["hand_size"]) <= 3 and "draw " in ol:
				sc += 28.0
			if int(ctx["turn_num"]) <= 4 and _is_ramp_spell(tl, ol):
				sc += 26.0
			if "creature" in tl or "planeswalker" in tl:
				sc += clampf(cmc * 3.0, 0.0, 22.0)
				if "enters" in ol or "whenever " in ol: sc += 10.0
			if "extra turn" in ol or "you win the game" in ol:
				sc += 35.0
		if "onto the battlefield" in effect_lower:
			sc += cmc * 4.0
		if sc > best_sc:
			best_sc = sc
			best_card = c
	return best_card

func pick_ai_target(ai_pid: int, effect_lower: String, source_card: Node3D = null) -> Variant:
	var reqs := OracleParser.extract_target_requirements(effect_lower)
	if reqs.size() >= 2:
		var r1: String = reqs[0]
		var r2: String = reqs[1]
		var is_fight_or_bite: bool = ("fights" in effect_lower or " fight " in effect_lower or "deals damage equal to its power" in effect_lower or "deals damage equal to that creature's power" in effect_lower)
		if is_fight_or_bite or ("you control" in r1 and ("don't control" in r2 or "opponent controls" in r2)):
			var own_cands: Array[Node3D] = []
			var opp_cands: Array[Node3D] = []
			for c in engine.battlefield_non_lands + engine.battlefield_lands:
				if not is_instance_valid(c) or not c.is_on_battlefield: continue
				if MagicRules.is_legal_target(c, r1, ai_pid, source_card): own_cands.append(c)
				if MagicRules.is_legal_target(c, r2, ai_pid, source_card): opp_cands.append(c)
			if own_cands.is_empty() or opp_cands.is_empty():
				return null
			own_cands.sort_custom(func(a: Node3D, b: Node3D): return int(a.dynamic_power) > int(b.dynamic_power))
			opp_cands.sort_custom(func(a: Node3D, b: Node3D): return _score_permanent_threat(a) > _score_permanent_threat(b))
			var bonus_p: int = 1 if ("+1/+1" in effect_lower) else 0
			var is_actual_fight: bool = ("fights" in effect_lower or " fight " in effect_lower)
			for oc in own_cands:
				var my_p: int = int(oc.dynamic_power) + bonus_p
				var my_t: int = int(oc.dynamic_toughness) + bonus_p - int(oc.marked_damage)
				var my_dt: bool = oc.has_method("has_keyword") and bool(oc.has_keyword("deathtouch"))
				for ec in opp_cands:
					if ec == oc: continue
					var opp_p: int = int(ec.dynamic_power)
					var opp_t: int = int(ec.dynamic_toughness) - int(ec.marked_damage)
					var can_kill: bool = (my_p >= opp_t) or my_dt
					var survives: bool = (not is_actual_fight) or (opp_p < my_t and not (ec.has_method("has_keyword") and bool(ec.has_keyword("deathtouch"))))
					if can_kill and survives:
						return [oc, ec]
			if not is_actual_fight:
				for ec in opp_cands:
					if ec != own_cands[0]:
						return [own_cands[0], ec]
			return null
	var req := reqs[0] if not reqs.is_empty() else ""
	var is_aura_src: bool = source_card != null and is_instance_valid(source_card) and MagicRules.is_aura(source_card.card_data)
	if is_aura_src and req.is_empty():
		req = str(source_card.parsed_abilities.get("enchant_target", "creature")) if ("parsed_abilities" in source_card) else "creature"
	var tgt_zone := OracleParser.extract_target_zone(req)

	if tgt_zone == "graveyard":
		var best_gy: Node3D = null
		var best_cmc := -1.0
		var gy_pools: Array = []
		if ai_pid == engine.local_player_id:
			gy_pools.append(engine.graveyard_stack)
		for p_key in engine.player_graveyards.keys():
			gy_pools.append(engine.player_graveyards[p_key])
		for pool in gy_pools:
			for c in pool:
				if not is_instance_valid(c): continue
				if not MagicRules.is_legal_target(c, req, ai_pid, source_card): continue
				var cmc_val: float = float(c.card_data.get("cmc", 0.0)) + (6.0 if MagicRules.is_creature(c.card_data, 0, c) else 0.0)
				if cmc_val > best_cmc:
					best_cmc = cmc_val
					best_gy = c
		return best_gy

	if tgt_zone == "exile":
		var ex_pools: Array = [engine.exile_stack]
		for p_key in engine.player_exile.keys():
			ex_pools.append(engine.player_exile[p_key])
		for pool in ex_pools:
			for c in pool:
				if is_instance_valid(c) and MagicRules.is_legal_target(c, req, ai_pid, source_card):
					return c
		return null

	if tgt_zone == "stack":
		return null

	var is_harmful_aura: bool = is_aura_src and ("can't attack" in effect_lower or "can't block" in effect_lower or "doesn't untap" in effect_lower or "loses all abilities" in effect_lower or "you control enchanted" in effect_lower or "gets -" in effect_lower)
	var is_beneficial: bool = (is_aura_src and not is_harmful_aura) or ("exile" in effect_lower and "return" in effect_lower and "battlefield" in effect_lower) or "creature you control" in effect_lower or "aura" in effect_lower or "+1/+1" in effect_lower or "gains hexproof" in effect_lower or "gains indestructible" in effect_lower or "untap target" in effect_lower
	if is_beneficial:
		var best_own: Node3D = null
		var best_p := -1
		for c in engine.battlefield_non_lands:
			if is_instance_valid(c) and c.is_on_battlefield and MagicRules.is_creature(c.card_data, 0, c) and engine.get_card_owner_id(c) == ai_pid:
				if not req.is_empty() and not MagicRules.is_legal_target(c, req, ai_pid, source_card): continue
				var sc_own: int = int(c.dynamic_power) + (15 if "enters" in str(MagicRules.get_card_attribute(c.card_data, "oracle_text", "")).to_lower() else 0) + (8 if (c.has_meta("is_commander") and bool(c.get_meta("is_commander"))) else 0)
				if sc_own > best_p:
					best_p = sc_own
					best_own = c
		return best_own

	if "creature" in effect_lower or "permanent" in effect_lower or "artifact" in effect_lower or "enchantment" in effect_lower or "planeswalker" in effect_lower:
		var best_opp: Node3D = null
		var best_threat := -1
		for c in engine.battlefield_non_lands + engine.battlefield_lands:
			if is_instance_valid(c) and c.is_on_battlefield and engine.get_card_owner_id(c) != ai_pid:
				if not req.is_empty() and not MagicRules.is_legal_target(c, req, ai_pid, source_card): continue
				var threat: int = _score_permanent_threat(c)
				if threat > best_threat:
					best_threat = threat
					best_opp = c
		return best_opp
	var opp_pick := _pick_target_opponent(ai_pid)
	if opp_pick > 0 and not MagicRules.player_has_shroud(opp_pick, engine) and not MagicRules.player_has_hexproof(opp_pick, engine):
		return opp_pick
	for alt_pid in [1, 2, 3, 4]:
		if alt_pid != ai_pid and not engine.is_player_eliminated(alt_pid) and not MagicRules.player_has_shroud(alt_pid, engine) and not MagicRules.player_has_hexproof(alt_pid, engine):
			return alt_pid
	return null

# --- COMBAT & END-OF-TURN INSTANTS ---

func _can_ai_cast_combat_instant(pid: int) -> bool:
	var being_attacked := false
	for atk in engine.battlefield_non_lands:
		if is_instance_valid(atk) and bool(atk.get("is_attacking")) and int(atk.get("attacking_target_player_id")) == pid:
			being_attacked = true
			break
	if not being_attacked:
		return false
	for card in engine.player_hands.get(pid, []):
		if not is_instance_valid(card): continue
		if not MagicRules.can_cast_at_instant_speed(card.card_data, 0, pid, engine): continue
		var ol := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_lower()
		if "destroy target" in ol or "exile target" in ol or "deals " in ol:
			return true
	return false

func _run_ai_combat_instant(pid: int) -> void:
	# Prioritize removing the deadliest attacker swinging at this AI
	var incoming_atks: Array[Node3D] = []
	for atk in engine.battlefield_non_lands:
		if is_instance_valid(atk) and bool(atk.get("is_attacking")) and int(atk.get("attacking_target_player_id")) == pid:
			incoming_atks.append(atk)
	if incoming_atks.is_empty():
		return
	incoming_atks.sort_custom(func(a: Node3D, b: Node3D): return _score_permanent_threat(a) > _score_permanent_threat(b))

	for card in engine.player_hands.get(pid, []).duplicate():
		if not is_instance_valid(card): continue
		if not MagicRules.can_cast_at_instant_speed(card.card_data, 0, pid, engine): continue
		var ol := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_lower()
		if not ("destroy target" in ol or "exile target" in ol or "deals " in ol): continue
		var req := OracleParser.extract_target_requirement(ol)
		var chosen_tgt: Node3D = null
		for atk in incoming_atks:
			if MagicRules.is_legal_target(atk, req, pid, card):
				chosen_tgt = atk
				break
		if chosen_tgt == null:
			continue
		var mana_cost := _resolve_ai_cast_cost(card, pid)
		if mana_cost == "__INVALID_X__": continue
		if engine.can_pay_and_drain_cost(mana_cost, pid):
			card.set_meta("chosen_target", chosen_tgt)
			card.set_meta("target_requirement", req)
			if card.has_method("make_active"): card.make_active(card.card_data)
			_record_ai_decision(pid, "removal_patience", str(card.card_data.get("name", "")))
			engine.zone_manager.move_to_stack(card)
			return

func _score_permanent_threat(perm: Node3D) -> int:
	if not is_instance_valid(perm): return 0
	var sc: int = maxi(0, int(perm.dynamic_power)) * 2 + maxi(0, int(perm.dynamic_toughness))
	if perm.has_meta("is_commander") and bool(perm.get_meta("is_commander")): sc += 14
	var ol := str(MagicRules.get_card_attribute(perm.card_data, "oracle_text", "")).to_lower()
	if MagicRules.is_planeswalker(perm.card_data): sc += 12
	for kw_t in ["extra turn", "whenever ", "draw ", "each opponent", "twice", "proliferate", "double", "flying", "trample", "indestructible"]:
		if kw_t in ol: sc += 5
	if float(perm.card_data.get("cmc", 0.0)) >= 5.0: sc += 5
	return sc

func _has_counterspell_in_hand(pid: int) -> bool:
	for card in engine.player_hands.get(pid, []):
		if is_instance_valid(card):
			var ol := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_lower()
			if "counter target" in ol: return true
	return false

func _has_instant_removal_in_hand(pid: int) -> bool:
	for card in engine.player_hands.get(pid, []):
		if is_instance_valid(card) and MagicRules.can_cast_at_instant_speed(card.card_data, 0, pid, engine):
			var ol := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_lower()
			if "destroy target" in ol or "exile target" in ol: return true
	return false

func _count_ai_untapped_mana(pid: int) -> int:
	var cnt := 0
	for p in engine.battlefield_lands + engine.battlefield_non_lands:
		if is_instance_valid(p) and not p.is_tapped and engine.get_card_controller_id(p) == pid:
			if not OracleParser.parse_mana_abilities(p.card_data, p).is_empty():
				cnt += 1
	return cnt

func perform_ai_mulligan(pid: int, shuffled: Array, hand_size: int, sleeve_tex: Texture2D, hand_cont: Node3D) -> void:
	for mull_i in range(2):
		var land_cnt := 0
		var early_plays := 0
		for hc in engine.player_hands.get(pid, []):
			if not is_instance_valid(hc): continue
			if MagicRules.is_land(hc.card_data): land_cnt += 1
			elif float(hc.card_data.get("cmc", 0.0)) <= 3.0: early_plays += 1
		var ok_hand := (land_cnt >= 2 and land_cnt <= 4 and (early_plays >= 1 or mull_i >= 1)) if difficulty >= Difficulty.TUNED else (land_cnt >= 2 and land_cnt <= 5)
		if ok_hand or shuffled.size() < 14:
			return
		for hc in engine.player_hands[pid]:
			if is_instance_valid(hc): hc.queue_free()
		engine.player_hands[pid].clear()
		shuffled.shuffle()
		for i in range(hand_size):
			var mc: Node3D = engine._instantiate_card()
			mc.card_data = shuffled[i]
			mc.set_meta("owner_id", pid)
			if sleeve_tex and mc.has_method("set_sleeve_texture"): mc.set_sleeve_texture(sleeve_tex)
			engine.connect_card_signals(mc)
			hand_cont.add_child(mc)
			mc.setup_library()
			engine.player_hands[pid].append(mc)
		var to_bottom := mull_i + 1
		for _b in range(to_bottom):
			if engine.player_hands[pid].size() <= 4: break
			var worst_c: Node3D = engine.player_hands[pid][-1]
			var worst_sc := -999.0
			for hc in engine.player_hands[pid]:
				var sc := float(hc.card_data.get("cmc", 0.0)) + (6.0 if MagicRules.is_land(hc.card_data) and land_cnt > 4 else 0.0)
				if sc > worst_sc: worst_sc = sc; worst_c = hc
			engine.player_hands[pid].erase(worst_c)
			if is_instance_valid(worst_c): worst_c.queue_free()

func _can_ai_cast_eot_instant(pid: int) -> bool:
	for card in engine.player_hands.get(pid, []):
		if not is_instance_valid(card): continue
		if not MagicRules.can_cast_at_instant_speed(card.card_data, 0, pid, engine): continue
		var ol := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_lower()
		var tl := MagicRules.get_card_type_line(card.card_data).to_lower()
		if "draw " in ol or "scry " in ol or "surveil " in ol or "flash" in ol or "destroy target" in ol or "exile target" in ol or "search your library" in ol or ("creature" in tl and "flash" in ol):
			return true
	return false

func _run_ai_eot_instant(pid: int) -> void:
	for card in engine.player_hands.get(pid, []).duplicate():
		if not is_instance_valid(card): continue
		if not MagicRules.can_cast_at_instant_speed(card.card_data, 0, pid, engine): continue
		var ol := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_lower()
		var tl := MagicRules.get_card_type_line(card.card_data).to_lower()
		var is_eot_play: bool = ("draw " in ol or "scry " in ol or "surveil " in ol or "search your library" in ol or "destroy target" in ol or "exile target" in ol or ("creature" in tl and "flash" in ol))
		if not is_eot_play: continue
		var tgt: Variant = pick_ai_target(pid, ol, card) if "target" in ol else null
		if "target" in ol and tgt == null: continue
		if ("destroy target" in ol or "exile target" in ol) and tgt is Node3D and _score_permanent_threat(tgt as Node3D) < 12:
			continue
		var mana_cost := _resolve_ai_cast_cost(card, pid)
		if mana_cost == "__INVALID_X__": continue
		if engine.can_pay_and_drain_cost(mana_cost, pid):
			if tgt != null:
				card.set_meta("chosen_target", tgt)
				card.set_meta("target_requirement", OracleParser.extract_target_requirement(ol))
			if card.has_method("make_active"): card.make_active(card.card_data)
			_record_ai_decision(pid, "card_draw" if "draw " in ol else "removal_patience", str(card.card_data.get("name", "")))
			engine.zone_manager.move_to_stack(card)
			return
