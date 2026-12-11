class_name TurnManager
extends Node

func _get_eb() -> Node:
	return get_node_or_null("/root/EventBus")


enum TurnPhase {
	UNTAP, UPKEEP, DRAW_STEP, PRECOMBAT_MAIN,
	COMBAT_BEGIN, COMBAT_DECLARE_ATTACKERS, COMBAT_DECLARE_BLOCKERS, COMBAT_DAMAGE, COMBAT_END,
	POSTCOMBAT_MAIN, END, CLEANUP
}

const PHASE_ICONS := {
	TurnPhase.UNTAP: "↻",
	TurnPhase.UPKEEP: "⏳",
	TurnPhase.DRAW_STEP: "🃏",
	TurnPhase.PRECOMBAT_MAIN: "Ⅰ",
	TurnPhase.COMBAT_BEGIN: "⚔",
	TurnPhase.COMBAT_DECLARE_ATTACKERS: "🗡",
	TurnPhase.COMBAT_DECLARE_BLOCKERS: "🛡",
	TurnPhase.COMBAT_DAMAGE: "💥",
	TurnPhase.COMBAT_END: "⚑",
	TurnPhase.POSTCOMBAT_MAIN: "Ⅱ",
	TurnPhase.END: "🌙",
	TurnPhase.CLEANUP: "🧹"
}

const PHASE_NAMES := {
	TurnPhase.UNTAP: "Beginning — Untap",
	TurnPhase.UPKEEP: "Beginning — Upkeep",
	TurnPhase.DRAW_STEP: "Beginning — Draw",
	TurnPhase.PRECOMBAT_MAIN: "Pre-combat Main Phase",
	TurnPhase.COMBAT_BEGIN: "Combat — Beginning",
	TurnPhase.COMBAT_DECLARE_ATTACKERS: "Combat — Declare Attackers",
	TurnPhase.COMBAT_DECLARE_BLOCKERS: "Combat — Declare Blockers",
	TurnPhase.COMBAT_DAMAGE: "Combat — Damage Step",
	TurnPhase.COMBAT_END: "Combat — End of Combat",
	TurnPhase.POSTCOMBAT_MAIN: "Post-combat Main Phase",
	TurnPhase.END: "Ending — End Step",
	TurnPhase.CLEANUP: "Ending — Cleanup"
}

const CLOCKWISE_ORDER: Array[int] = [1, 2, 3, 4]

var engine: Node = null

var active_player_id: int = 1
var priority_player_id: int = 1
var priority_passes_count: int = 0
var current_turn_phase: TurnPhase = TurnPhase.UNTAP
var turn_number: int = 1

var phase_stops: Dictionary = {}
var pass_until_end_step: bool = false
var pass_until_my_turn: bool = false
var extra_turn_queue: Array[int] = []
var extra_combat_phases: int = 0
var delayed_triggers: Array[Dictionary] = []
var _auto_pass_seq: int = 0
var _auto_pass_key: String = ""
var _last_priority_change_msec: int = 0
var _mp_watchdog_accum: float = 0.0
var _cleanup_discard_pending: bool = false

func setup(main_engine: Node) -> void:
	engine = main_engine
	_last_priority_change_msec = Time.get_ticks_msec()

func invalidate_auto_pass() -> void:
	_auto_pass_seq += 1
	_auto_pass_key = ""

func _mark_priority_changed() -> void:
	_last_priority_change_msec = Time.get_ticks_msec()
	invalidate_auto_pass()

func sync_local_yield_state() -> void:
	if not engine or not engine.network_manager:
		return
	var is_y: bool = pass_until_my_turn or pass_until_end_step
	engine.network_manager.seat_yielding[engine.local_player_id] = is_y
	if engine.is_network_multiplayer():
		engine.network_manager.dispatch_game_action("SET_YIELD_STATE", {"pid": engine.local_player_id, "yielding": is_y})

func _process(delta: float) -> void:
	if not engine or not engine.is_network_multiplayer() or not engine.network_manager.is_hosting:
		return
	if engine.mulligan_phase_active or (engine.has_method("is_decision_popup_open") and engine.is_decision_popup_open()):
		return
	_mp_watchdog_accum += delta
	if _mp_watchdog_accum < 0.75:
		return
	_mp_watchdog_accum = 0.0
	var elapsed := Time.get_ticks_msec() - _last_priority_change_msec
	if elapsed < 1600:
		return
	if not engine.is_human_seat(priority_player_id):
		if engine.ai_controller and engine.ai_controller.should_ai_act_on_priority(priority_player_id):
			if not engine.ai_controller._is_thinking:
				engine.ai_controller.schedule_ai_action(priority_player_id)
		else:
			pass_priority()
	elif priority_player_id != engine.local_player_id and elapsed >= 2200:
		var remote_yielding := bool(engine.network_manager.seat_yielding.get(priority_player_id, false))
		if remote_yielding and engine.active_stack.is_empty():
			if not (current_turn_phase == TurnPhase.COMBAT_DECLARE_BLOCKERS and engine.combat_manager.has_attackers_declared()):
				pass_priority()


func get_next_player_id(current_pid: int) -> int:
	var idx := CLOCKWISE_ORDER.find(current_pid)
	if idx == -1: idx = 0
	for step in range(1, CLOCKWISE_ORDER.size() + 1):
		var cand: int = CLOCKWISE_ORDER[(idx + step) % CLOCKWISE_ORDER.size()]
		if not engine.has_method("is_player_eliminated") or not engine.is_player_eliminated(cand):
			return cand
	return CLOCKWISE_ORDER[(idx + 1) % CLOCKWISE_ORDER.size()]

func set_starting_player(pid: int) -> void:
	if engine: engine.game_started = true
	active_player_id = pid
	priority_player_id = pid
	priority_passes_count = 0
	current_turn_phase = TurnPhase.UNTAP
	turn_number = 1
	if _get_eb(): _get_eb().notify_turn(active_player_id, turn_number)
	if _get_eb(): _get_eb().notify_phase(current_turn_phase)
	if engine.is_network_multiplayer() and engine.network_manager.is_hosting and engine.has_method("sync_network_state"):
		engine.sync_network_state()


func has_local_player_interaction() -> bool:
	if bool(phase_stops.get(current_turn_phase, false)):
		return true
	if pass_until_my_turn and active_player_id != engine.local_player_id and engine.active_stack.is_empty():
		if current_turn_phase == TurnPhase.COMBAT_DECLARE_BLOCKERS and engine.combat_manager.has_attackers_declared():
			pass
		else:
			return false
	if current_turn_phase == TurnPhase.COMBAT_DECLARE_BLOCKERS and engine.combat_manager.has_attackers_declared():
		for c in engine.battlefield_non_lands + engine.battlefield_lands:
			if is_instance_valid(c) and bool(c.get("is_attacking")) and int(c.get("attacking_target_player_id")) == engine.local_player_id:
				for blk in engine.battlefield_non_lands + engine.battlefield_lands:
					if is_instance_valid(blk) and engine.get_card_controller_id(blk) == engine.local_player_id and MagicRules.is_creature(blk.card_data, 0, blk) and not blk.is_tapped:
						return true
	if active_player_id == engine.local_player_id and current_turn_phase == TurnPhase.COMBAT_DECLARE_ATTACKERS and not _get_undeclared_must_attack_creatures(engine.local_player_id).is_empty():
		return true
	if active_player_id == engine.local_player_id and not pass_until_end_step:
		if current_turn_phase == TurnPhase.COMBAT_DECLARE_ATTACKERS and (_has_eligible_attackers(engine.local_player_id) or engine.combat_manager.has_attackers_declared()):
			return true
	if engine.has_method("has_any_playable_card") and engine.has_any_playable_card():
		return true
	return false

func _schedule_paced_auto_pass() -> void:
	if not engine or not engine.game_started or engine.mulligan_phase_active:
		return
	if engine.combat_manager and bool(engine.combat_manager.get("combat_lunge_resolving")):
		return
	if engine.has_method("is_decision_popup_open") and engine.is_decision_popup_open():
		return
	var key := "%d|%d|%d|%d" % [priority_player_id, int(current_turn_phase), priority_passes_count, engine.active_stack.size()]
	if _auto_pass_key == key:
		return
	_auto_pass_seq += 1
	_auto_pass_key = key
	var my_seq := _auto_pass_seq
	var tree := get_tree()
	if tree == null:
		_auto_pass_key = ""
		return
	var is_yielding: bool = pass_until_my_turn or pass_until_end_step
	var base_act_delay: float = clampf(float(engine.action_delay_seconds), 0.5, 5.0) if (engine and "action_delay_seconds" in engine) else 1.0
	var delay := maxf(0.25, base_act_delay * 0.55) if is_yielding else base_act_delay
	if engine and not engine.active_stack.is_empty():
		delay = maxf(0.30, base_act_delay * 0.65) if is_yielding else minf(5.0, base_act_delay + 0.15)
	elif engine and engine.combat_manager and engine.combat_manager.has_attackers_declared() and current_turn_phase in [TurnPhase.COMBAT_DECLARE_ATTACKERS, TurnPhase.COMBAT_DECLARE_BLOCKERS, TurnPhase.COMBAT_DAMAGE, TurnPhase.COMBAT_END]:
		delay = maxf(0.35, base_act_delay * 0.75) if is_yielding else minf(5.0, base_act_delay + 0.25)
	tree.create_timer(delay).timeout.connect(func():
		if my_seq != _auto_pass_seq: return
		_auto_pass_key = ""
		if not is_instance_valid(engine) or not engine.game_started or engine.mulligan_phase_active: return
		if engine.has_method("is_decision_popup_open") and engine.is_decision_popup_open(): return
		if priority_player_id == engine.local_player_id and not has_local_player_interaction():
			pass_priority()
		elif not engine.is_human_seat(priority_player_id) and (not engine.is_network_multiplayer() or engine.network_manager.is_hosting) and not (engine.ai_controller and engine.ai_controller.should_ai_act_on_priority(priority_player_id)):
			pass_priority()
	)

func is_local_player_turn() -> bool:
	return active_player_id == engine.local_player_id

func holds_priority(player_id: int = -1) -> bool:
	var pid: int = player_id if player_id > 0 else engine.local_player_id
	return priority_player_id == pid

func can_act_sorcery_speed(player_id: int = -1, ignore_announced_card: Node3D = null) -> bool:
	var pid: int = player_id if player_id > 0 else engine.local_player_id
	var is_main := (current_turn_phase == TurnPhase.PRECOMBAT_MAIN or current_turn_phase == TurnPhase.POSTCOMBAT_MAIN)
	var stack_clear: bool = engine.active_stack.is_empty() or (ignore_announced_card != null and engine.active_stack.size() == 1 and engine.active_stack[0] == ignore_announced_card)
	return active_player_id == pid and priority_player_id == pid and stack_clear and is_main

func toggle_stop(phase: TurnPhase) -> void:
	phase_stops[phase] = not bool(phase_stops.get(phase, false))
	if _get_eb(): _get_eb().notify_phase(current_turn_phase)

func request_primary_action() -> void:
	pass_priority()

func request_pass_turn() -> void:
	pass_until_end_step = true
	sync_local_yield_state()
	if not engine.is_network_multiplayer() or priority_player_id == engine.local_player_id or engine.network_manager.is_hosting:
		pass_priority()

func break_yield_on_threat(reason: String = "") -> void:
	if not pass_until_my_turn and not pass_until_end_step:
		return
	pass_until_my_turn = false
	pass_until_end_step = false
	invalidate_auto_pass()
	sync_local_yield_state()
	if _get_eb(): _get_eb().notify_phase(current_turn_phase)
	if engine and engine.has_method("refresh_playable_card_glows"):
		engine.refresh_playable_card_glows()
	if engine and engine.hud_manager and engine.hud_manager.has_method("show_toast") and not reason.is_empty():
		engine.hud_manager.show_toast("Auto-Yield paused: %s" % reason, Color(1.0, 0.78, 0.30, 1.0))

func toggle_yield_until_my_turn() -> void:
	pass_until_my_turn = not pass_until_my_turn
	sync_local_yield_state()
	if _get_eb(): _get_eb().notify_phase(current_turn_phase)
	if pass_until_my_turn and priority_player_id == engine.local_player_id and engine.active_stack.is_empty():
		pass_priority()
	elif not pass_until_my_turn:
		invalidate_auto_pass()
		if engine and engine.has_method("refresh_playable_card_glows"):
			engine.refresh_playable_card_glows()

func get_active_player_count() -> int:
	var cnt := 0
	for p in CLOCKWISE_ORDER:
		if not engine.has_method("is_player_eliminated") or not engine.is_player_eliminated(p):
			cnt += 1
	return maxi(1, cnt)

func pass_priority(from_network: bool = false) -> void:
	if not from_network and engine and (not engine.game_started or engine.mulligan_phase_active):
		return
	if not from_network and engine and engine.combat_manager and bool(engine.combat_manager.get("combat_lunge_resolving")):
		return
	if not from_network and engine and not engine.is_network_multiplayer() and engine.has_method("is_decision_popup_open") and engine.is_decision_popup_open():
		return
	if not from_network and engine and current_turn_phase == TurnPhase.COMBAT_DECLARE_ATTACKERS and priority_player_id == active_player_id and engine.active_stack.is_empty():
		var cur_atks: Array[Node3D] = []
		for ca in engine.battlefield_non_lands + engine.battlefield_lands:
			if is_instance_valid(ca) and bool(ca.get("is_attacking")) and engine.get_card_owner_id(ca) == active_player_id:
				cur_atks.append(ca)
		if cur_atks.size() == 1:
			var sole_ol := OracleParser.get_active_oracle_text_for_permanent(cur_atks[0]).to_lower()
			if "can't attack alone" in sole_ol:
				if active_player_id == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("show_toast"):
					engine.hud_manager.show_toast("%s can't attack alone!" % str(cur_atks[0].card_data.get("name", "Creature")), Color(1.0, 0.42, 0.24, 1.0))
					return
		var must_atks := _get_undeclared_must_attack_creatures(active_player_id)
		if not must_atks.is_empty():
			if active_player_id == engine.local_player_id:
				pass_until_end_step = false
				pass_until_my_turn = false
				if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
					engine.hud_manager.show_toast("%s is goaded / must attack if able!" % str(must_atks[0].card_data.get("name", "Creature")), Color(1.0, 0.42, 0.24, 1.0))
				return
	if not from_network and engine and current_turn_phase == TurnPhase.COMBAT_DECLARE_BLOCKERS and engine.active_stack.is_empty():
		for atk_l in engine.battlefield_non_lands:
			if not is_instance_valid(atk_l) or not bool(atk_l.get("is_attacking")): continue
			var atk_l_ol := OracleParser.get_active_oracle_text_for_permanent(atk_l).to_lower()
			if "all creatures able to block" in atk_l_ol:
				var def_p: int = int(atk_l.get("attacking_target_player_id"))
				if priority_player_id == def_p:
					for blk_cand in engine.battlefield_non_lands:
						if not is_instance_valid(blk_cand) or not blk_cand.is_on_battlefield: continue
						if engine.get_card_controller_id(blk_cand) != def_p or not MagicRules.is_creature(blk_cand.card_data, 0, blk_cand): continue
						if blk_cand.is_tapped or bool(blk_cand.get("is_blocking")): continue
						if CombatManager.can_creature_block(atk_l, blk_cand):
							if def_p == engine.local_player_id:
								if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
									engine.hud_manager.show_toast("%s must be blocked by all able creatures!" % str(atk_l.card_data.get("name", "Lure")), Color(1.0, 0.42, 0.24, 1.0))
								return
							else:
								blk_cand.set("is_blocking", true)
								blk_cand.set("blocking_target_creature", atk_l)
	_mark_priority_changed()
	if not from_network and engine.is_network_multiplayer():
		if priority_player_id == engine.local_player_id or engine.network_manager.is_hosting:
			engine.network_manager.dispatch_game_action("PASS_PRIORITY", {
				"passed_pid": priority_player_id,
				"turn": turn_number,
				"phase": int(current_turn_phase),
				"passes": priority_passes_count
			})
		else:
			return
	priority_passes_count += 1
	engine.event_ledger.log_event(GameEventLedger.EventType.PRIORITY_PASSED, {
		"passed_by": priority_player_id,
		"passes_count": priority_passes_count
	})

	if priority_passes_count >= get_active_player_count():
		priority_passes_count = 0
		priority_player_id = active_player_id
		if not engine.active_stack.is_empty():
			engine.resolve_top_stack_card()
			if engine.is_network_multiplayer() and engine.network_manager.is_hosting and engine.has_method("sync_network_state"):
				engine.sync_network_state()
			var paused_by_ui: bool = (not engine.is_network_multiplayer()) and engine.has_method("is_decision_popup_open") and engine.is_decision_popup_open()
			var can_drive_ai: bool = (not engine.is_network_multiplayer()) or engine.network_manager.is_hosting
			if not paused_by_ui:
				if engine.ai_controller and engine.ai_controller.should_ai_act_on_priority(priority_player_id):
					engine.ai_controller.schedule_ai_action(priority_player_id, 1.45)
				elif (priority_player_id == engine.local_player_id and not has_local_player_interaction()) or (can_drive_ai and not engine.is_human_seat(priority_player_id)):
					_schedule_paced_auto_pass()
		else:
			advance_turn_phase(false)
	else:
		priority_player_id = get_next_player_id(priority_player_id)
		var should_auto_pass_local: bool = (
			(pass_until_end_step and priority_player_id == engine.local_player_id and engine.active_stack.is_empty() and not bool(phase_stops.get(current_turn_phase, false)) and not (current_turn_phase == TurnPhase.END and active_player_id == engine.local_player_id))
			or (priority_player_id == engine.local_player_id and not has_local_player_interaction())
		)
		var can_drive_ai2: bool = (not engine.is_network_multiplayer()) or engine.network_manager.is_hosting
		if engine.ai_controller and engine.ai_controller.should_ai_act_on_priority(priority_player_id):
			engine.ai_controller.schedule_ai_action(priority_player_id)
		elif should_auto_pass_local or (can_drive_ai2 and not engine.is_human_seat(priority_player_id)):
			_schedule_paced_auto_pass()

	if _get_eb(): _get_eb().notify_priority(priority_player_id, priority_passes_count)

func advance_turn_phase(force_manual: bool = false) -> void:
	if not force_manual and engine and (not engine.game_started or engine.mulligan_phase_active):
		return
	var is_headless_all_ai: bool = (DisplayServer.get_name() == "headless" and engine != null and engine.local_player_id == 99)
	if not force_manual and not is_headless_all_ai and engine and not engine.is_network_multiplayer() and engine.has_method("is_decision_popup_open") and engine.is_decision_popup_open():
		return
	_mark_priority_changed()
	var steps_guard := 0
	while steps_guard < 14:
		steps_guard += 1
		_step_single_phase()
		if force_manual:
			break
		if not _should_auto_skip_current_phase():
			break

	if current_turn_phase == TurnPhase.COMBAT_DECLARE_BLOCKERS and engine.combat_manager.has_attackers_declared():
		if engine.ai_controller: engine.ai_controller.assign_ai_blockers()

	var ai_will_act: bool = engine.ai_controller != null and engine.ai_controller.should_ai_act_on_priority(priority_player_id)
	var yield_changed := false
	if pass_until_my_turn and active_player_id == engine.local_player_id and current_turn_phase in [TurnPhase.UNTAP, TurnPhase.UPKEEP, TurnPhase.DRAW_STEP, TurnPhase.PRECOMBAT_MAIN]:
		pass_until_my_turn = false
		yield_changed = true
	if pass_until_end_step:
		var hit_end: bool = (current_turn_phase == TurnPhase.END and active_player_id == engine.local_player_id)
		if hit_end or not engine.active_stack.is_empty() or bool(phase_stops.get(current_turn_phase, false)):
			pass_until_end_step = false
			yield_changed = true
		elif not ai_will_act and priority_player_id == engine.local_player_id:
			_schedule_paced_auto_pass()
	if yield_changed:
		sync_local_yield_state()

	var paused_by_ui3: bool = (not engine.is_network_multiplayer()) and engine.has_method("is_decision_popup_open") and engine.is_decision_popup_open()
	var can_drive_ai3: bool = (not engine.is_network_multiplayer()) or engine.network_manager.is_hosting
	if not paused_by_ui3:
		if ai_will_act:
			engine.ai_controller.schedule_ai_action(priority_player_id)
		elif (priority_player_id == engine.local_player_id and not has_local_player_interaction()) or (can_drive_ai3 and not engine.is_human_seat(priority_player_id)):
			_schedule_paced_auto_pass()

	if _get_eb(): _get_eb().notify_phase(current_turn_phase)

func _should_auto_skip_current_phase() -> bool:
	if not engine.active_stack.is_empty():
		return false
	if bool(phase_stops.get(current_turn_phase, false)):
		return false

	match current_turn_phase:
		TurnPhase.UNTAP:
			return true
		TurnPhase.UPKEEP:
			return not _has_upkeep_or_draw_trigger(TurnPhase.UPKEEP)
		TurnPhase.DRAW_STEP:
			return not _has_upkeep_or_draw_trigger(TurnPhase.DRAW_STEP)
		TurnPhase.COMBAT_BEGIN:
			return (not _has_beginning_of_combat_trigger()) and (not _has_eligible_attackers(active_player_id)) and (not bool(phase_stops.get(TurnPhase.COMBAT_DECLARE_ATTACKERS, false)))
		TurnPhase.COMBAT_DECLARE_ATTACKERS:
			return not _has_eligible_attackers(active_player_id)
		TurnPhase.COMBAT_DECLARE_BLOCKERS, TurnPhase.COMBAT_DAMAGE, TurnPhase.COMBAT_END:
			return not engine.combat_manager.has_attackers_declared()
		TurnPhase.CLEANUP:
			return not _cleanup_discard_pending
	return false

func _step_single_phase() -> void:
	priority_passes_count = 0

	match current_turn_phase:
		TurnPhase.UNTAP:
			engine.empty_mana_pool()
			if "draws_this_turn_by_player" in engine: engine.draws_this_turn_by_player.clear()
			if "draw_step_draws_this_turn_by_player" in engine: engine.draw_step_draws_this_turn_by_player.clear()
			if "permanents_put_into_graveyard_this_turn" in engine: engine.permanents_put_into_graveyard_this_turn = 0
			if "combat_damage_subtypes_by_player" in engine: engine.combat_damage_subtypes_by_player.clear()
			if "combat_damage_assassin_or_cmdr" in engine: engine.combat_damage_assassin_or_cmdr.clear()
			if "players_damaged_this_turn" in engine: engine.players_damaged_this_turn.clear()
			if "eot_mana_bonuses" in engine: engine.eot_mana_bonuses.clear()
			for c in engine.battlefield_non_lands + engine.battlefield_lands:
				if is_instance_valid(c):
					if "loyalty_activated_this_turn" in c: c.loyalty_activated_this_turn = false
					if "goaded_by_player_id" in c and int(c.goaded_by_player_id) == active_player_id:
						c.goaded_by_player_id = 0
						c.refresh_visual_status()
			current_turn_phase = TurnPhase.UPKEEP
			if "initiative_player_id" in engine and int(engine.initiative_player_id) == active_player_id:
				engine.advance_dungeon_for_player(active_player_id, "Undercity")
			if engine.initiative_player_id == active_player_id and engine.has_method("advance_dungeon_for_player"):
				engine.advance_dungeon_for_player(active_player_id, "Undercity")
			# Upkeep keyword triggers: Cumulative Upkeep, Echo, Vanishing, Fading, Rebound
			for uc in (engine.battlefield_non_lands + engine.battlefield_lands).duplicate():
				if not is_instance_valid(uc) or not uc.is_on_battlefield: continue
				if uc.has_meta("phased_out") and bool(uc.get_meta("phased_out")): continue
				if engine.get_card_controller_id(uc) != active_player_id: continue
				var pa: Dictionary = uc.parsed_abilities if "parsed_abilities" in uc else {}
				var u_name: String = str(uc.card_data.get("name", "Permanent"))
				var cu_cost: String = str(pa.get("cumulative_upkeep_cost", ""))
				if not cu_cost.is_empty():
					if uc.has_method("modify_named_counter"): uc.modify_named_counter("age", 1)
					var age_n: int = uc.get_named_counter("age") if uc.has_method("get_named_counter") else 1
					var tot_cu: String = OracleParser.multiply_mana_cost(cu_cost, age_n)
					if active_player_id == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
						var uc_ref: Node3D = uc as Node3D
						engine.hud_manager.open_choice_popup("CUMULATIVE UPKEEP — %s (%d Age)" % [u_name, age_n], ["Pay %s" % tot_cu, "Sacrifice %s" % u_name], func(c_i: int):
							if not is_instance_valid(uc_ref): return
							if c_i == 0 and engine.can_pay_and_drain_cost(tot_cu, active_player_id):
								pass
							else:
								engine.zone_manager.move_to_graveyard(uc_ref)
						)
					elif not engine.can_pay_and_drain_cost(tot_cu, active_player_id):
						engine.zone_manager.move_to_graveyard(uc)
						continue
				if uc.has_meta("echo_pending") and bool(uc.get_meta("echo_pending")):
					uc.remove_meta("echo_pending")
					var ec_cost: String = str(pa.get("echo_cost", ""))
					if not ec_cost.is_empty():
						if active_player_id == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
							var ec_ref: Node3D = uc as Node3D
							engine.hud_manager.open_choice_popup("ECHO — %s" % u_name, ["Pay Echo (%s)" % ec_cost, "Sacrifice %s" % u_name], func(e_i: int):
								if not is_instance_valid(ec_ref): return
								if e_i == 0 and engine.can_pay_and_drain_cost(ec_cost, active_player_id):
									pass
								else:
									engine.zone_manager.move_to_graveyard(ec_ref)
							)
						elif not engine.can_pay_and_drain_cost(ec_cost, active_player_id):
							engine.zone_manager.move_to_graveyard(uc)
							continue
				if bool(pa.get("has_vanishing", false)) and uc.has_method("get_named_counter"):
					var vt: int = uc.get_named_counter("time")
					if vt > 0:
						uc.modify_named_counter("time", -1)
						if uc.get_named_counter("time") <= 0:
							engine.zone_manager.move_to_graveyard(uc)
							continue
				if bool(pa.get("has_fading", false)) and uc.has_method("get_named_counter"):
					var ft: int = uc.get_named_counter("fade")
					if ft > 0:
						uc.modify_named_counter("fade", -1)
					else:
						engine.zone_manager.move_to_graveyard(uc)
						continue
			var ex_pool: Array = engine.exile_stack if active_player_id == engine.local_player_id else engine.player_exile.get(active_player_id, [])
			for rc in ex_pool.duplicate():
				if is_instance_valid(rc) and rc.has_meta("rebound_pending") and bool(rc.get_meta("rebound_pending")):
					rc.remove_meta("rebound_pending")
					if active_player_id == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
						var rc_ref: Node3D = rc as Node3D
						engine.hud_manager.open_choice_popup("REBOUND — %s" % str(rc.card_data.get("name", "Spell")), ["Cast Without Paying Mana Cost", "Leave in Exile"], func(r_i: int):
							if r_i == 0 and is_instance_valid(rc_ref):
								ex_pool.erase(rc_ref)
								engine.zone_manager.move_to_stack(rc_ref)
						)
					else:
						ex_pool.erase(rc)
						engine.zone_manager.move_to_stack(rc)
			for sc in ex_pool.duplicate():
				if is_instance_valid(sc) and sc.has_meta("suspended") and bool(sc.get_meta("suspended")) and sc.has_method("get_named_counter"):
					var t_cnt: int = sc.get_named_counter("time")
					if t_cnt > 0:
						sc.modify_named_counter("time", -1)
						if sc.get_named_counter("time") <= 0:
							sc.remove_meta("suspended")
							if MagicRules.is_creature(sc.card_data, 0, sc):
								var p_kw: Array = sc.get_meta("perm_granted_keywords") if sc.has_meta("perm_granted_keywords") else []
								if not ("Haste" in p_kw):
									p_kw.append("Haste")
									sc.set_meta("perm_granted_keywords", p_kw)
							ex_pool.erase(sc)
							engine.zone_manager.move_to_stack(sc)
		TurnPhase.UPKEEP:
			engine.empty_mana_pool()
			current_turn_phase = TurnPhase.DRAW_STEP
			if active_player_id == engine.local_player_id:
				engine.draw_card()
			else:
				engine._draw_opponent_card(active_player_id)
		TurnPhase.DRAW_STEP:
			engine.empty_mana_pool()
			current_turn_phase = TurnPhase.PRECOMBAT_MAIN
			engine.advance_sagas_for_player(active_player_id)
			if engine.has_method("roll_to_visit_attractions"): engine.roll_to_visit_attractions(active_player_id)
		TurnPhase.PRECOMBAT_MAIN:
			engine.empty_mana_pool()
			current_turn_phase = TurnPhase.COMBAT_BEGIN
		TurnPhase.COMBAT_BEGIN:
			engine.empty_mana_pool()
			current_turn_phase = TurnPhase.COMBAT_DECLARE_ATTACKERS
		TurnPhase.COMBAT_DECLARE_ATTACKERS:
			engine.empty_mana_pool()
			current_turn_phase = TurnPhase.COMBAT_DECLARE_BLOCKERS
		TurnPhase.COMBAT_DECLARE_BLOCKERS:
			engine.empty_mana_pool()
			for atk in engine.battlefield_non_lands + engine.battlefield_lands:
				if not is_instance_valid(atk) or not bool(atk.get("is_attacking")): continue
				var blk_list: Array = []
				for blk in engine.battlefield_non_lands + engine.battlefield_lands:
					if is_instance_valid(blk) and bool(blk.get("is_blocking")) and blk.get("blocking_target_creature") == atk:
						blk_list.append(blk)
				var atk_kw_n: Dictionary = atk.parsed_abilities.get("kw_numbers", {}) if "parsed_abilities" in atk else {}
				if blk_list.is_empty():
					var fr_n: int = int(atk_kw_n.get("frenzy", 0))
					if fr_n > 0:
						atk.temp_power_modifier += fr_n; atk.refresh_visual_status()
				else:
					var aff_n: int = int(atk_kw_n.get("afflict", 0))
					var def_p: int = int(atk.get("attacking_target_player_id"))
					if aff_n > 0 and def_p > 0: engine.modify_life(def_p, -aff_n)
					var bsh_n: int = int(atk_kw_n.get("bushido", 0))
					if bsh_n > 0:
						atk.temp_power_modifier += bsh_n; atk.temp_toughness_modifier += bsh_n; atk.refresh_visual_status()
					var rmp_n: int = int(atk_kw_n.get("rampage", 0))
					if rmp_n > 0 and blk_list.size() > 1:
						var rb := rmp_n * (blk_list.size() - 1)
						atk.temp_power_modifier += rb; atk.temp_toughness_modifier += rb; atk.refresh_visual_status()
					var atk_flank: bool = atk.has_method("has_keyword") and bool(atk.has_keyword("flanking"))
					for b_c in blk_list:
						var b_kw_n: Dictionary = b_c.parsed_abilities.get("kw_numbers", {}) if "parsed_abilities" in b_c else {}
						var b_bsh: int = int(b_kw_n.get("bushido", 0))
						if b_bsh > 0:
							b_c.temp_power_modifier += b_bsh; b_c.temp_toughness_modifier += b_bsh; b_c.refresh_visual_status()
						if atk_flank and not (b_c.has_method("has_keyword") and bool(b_c.has_keyword("flanking"))):
							b_c.temp_power_modifier -= 1; b_c.temp_toughness_modifier -= 1; b_c.refresh_visual_status()
			if engine.combat_manager.has_method("prompt_damage_order_if_needed"):
				engine.combat_manager.prompt_damage_order_if_needed()
			current_turn_phase = TurnPhase.COMBAT_DAMAGE
		TurnPhase.COMBAT_DAMAGE:
			engine.empty_mana_pool()
			current_turn_phase = TurnPhase.COMBAT_END
		TurnPhase.COMBAT_END:
			engine.empty_mana_pool()
			if extra_combat_phases > 0:
				extra_combat_phases -= 1
				current_turn_phase = TurnPhase.COMBAT_BEGIN
			else:
				current_turn_phase = TurnPhase.POSTCOMBAT_MAIN
		TurnPhase.POSTCOMBAT_MAIN:
			engine.empty_mana_pool()
			current_turn_phase = TurnPhase.END
			if engine.monarch_player_id == active_player_id:
				if active_player_id == engine.local_player_id: engine.draw_card()
				else: engine._draw_opponent_card(active_player_id)
		TurnPhase.END:
			engine.empty_mana_pool()
			var rem_dt: Array[Dictionary] = []
			for dt in delayed_triggers:
				var req_apid: int = int(dt.get("active_player_id_filter", -1))
				if int(dt.get("phase", TurnPhase.END)) == TurnPhase.END and (req_apid <= 0 or req_apid == active_player_id):
					if dt.has("callback") and dt["callback"] is Callable and (dt["callback"] as Callable).is_valid():
						(dt["callback"] as Callable).call()
					else:
						AbilityResolver.execute_effect_text(str(dt.get("effect", "")), dt.get("source", null), dt.get("target", null), engine, int(dt.get("owner_id", active_player_id)))
				else:
					rem_dt.append(dt)
			delayed_triggers = rem_dt
			for c in (engine.battlefield_non_lands + engine.battlefield_lands).duplicate():
				if is_instance_valid(c) and c.has_meta("unearthed") and bool(c.get_meta("unearthed")):
					c.remove_meta("unearthed")
					engine.zone_manager.move_to_exile(c)
			current_turn_phase = TurnPhase.CLEANUP
			var max_h: int = engine.get_player_max_hand_size(active_player_id) if engine.has_method("get_player_max_hand_size") else 7
			var cur_h: Array = engine.hand_cards if active_player_id == engine.local_player_id else engine.player_hands.get(active_player_id, [])
			var excess: int = cur_h.size() - max_h
			if excess > 0:
				if active_player_id == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_discard_to_hand_size_popup"):
					_cleanup_discard_pending = true
					engine.hud_manager.open_discard_to_hand_size_popup(excess, max_h, func(chosen_cards: Array):
						for dc in chosen_cards:
							if is_instance_valid(dc):
								engine.hand_cards.erase(dc)
								engine._on_card_to_graveyard(dc)
						engine.zone_manager.update_hand_positions(true)
						_cleanup_discard_pending = false
						advance_turn_phase(false)
					)
				else:
					var ai_cands := cur_h.duplicate()
					ai_cands.sort_custom(func(a: Node3D, b: Node3D): return float(a.card_data.get("cmc", 0.0)) > float(b.card_data.get("cmc", 0.0)))
					for _di in range(mini(excess, ai_cands.size())):
						var dc: Node3D = ai_cands[_di]
						if is_instance_valid(dc):
							cur_h.erase(dc)
							if dc.has_method("make_active"): dc.make_active(dc.card_data)
							engine._on_card_to_graveyard(dc)
					engine.zone_manager.update_opponent_hand_positions(active_player_id)
			if engine.has_meta("cant_lose_until_eot"):
				engine.remove_meta("cant_lose_until_eot")
			for c in engine.battlefield_non_lands + engine.battlefield_lands:
				if is_instance_valid(c):
					c.temp_power_modifier = 0
					c.temp_toughness_modifier = 0
					if "marked_damage" in c: c.marked_damage = 0
					if "regeneration_shields" in c: c.regeneration_shields = 0
					if "has_deathtouch_damage" in c: c.has_deathtouch_damage = false
					if c.has_method("refresh_visual_status"): c.refresh_visual_status()
					if c.has_meta("temp_granted_keywords"): c.remove_meta("temp_granted_keywords")
					for tm_k in ["temp_added_types", "temp_removed_types", "temp_type_replace", "temp_added_colors", "temp_color_replace"]:
						if c.has_meta(tm_k): c.remove_meta(tm_k)
					if c.has_meta("base_pt_override") and (c.has_meta("base_pt_until_eot") or c.has_meta("animated_until_eot") or not MagicRules.is_land(c.card_data)):
						c.remove_meta("base_pt_override")
						c.remove_meta("base_pt_until_eot")
					if c.has_meta("pt_switched"): c.remove_meta("pt_switched")
					if c.has_meta("animated_until_eot"):
						c.remove_meta("animated_until_eot")
						if "type_overrides" in c: c.type_overrides.erase("Creature")
					if c.has_meta("crewed_until_eot"):
						c.remove_meta("crewed_until_eot")
						if "type_overrides" in c: c.type_overrides.erase("Creature")
					if c.has_meta("saddled_until_eot"):
						c.remove_meta("saddled_until_eot")
					if c.has_meta("control_until_eot") and bool(c.get_meta("control_until_eot")):
						c.remove_meta("control_until_eot")
						c.remove_meta("control_override_player_id")
						engine.zone_manager.update_battlefield_positions(true)
		TurnPhase.CLEANUP:
			engine.empty_mana_pool()
			engine.run_state_based_actions()
			if not engine.active_stack.is_empty():
				priority_player_id = active_player_id
				if _get_eb(): _get_eb().notify_phase(current_turn_phase)
				return
			if engine.battlefield_day_night == "Day" and engine.spells_cast_this_turn == 0:
				engine.set_day_night("Night")
			elif engine.battlefield_day_night == "Night" and engine.spells_cast_this_turn >= 2:
				engine.set_day_night("Day")
			if "last_turn_spells_cast" in engine:
				engine.last_turn_spells_cast = engine.spells_cast_this_turn
			if "last_turn_max_player_spells" in engine:
				var max_p_sp := 0
				for sp_v in engine.spells_cast_by_player_this_turn.values():
					max_p_sp = maxi(max_p_sp, int(sp_v))
				engine.last_turn_max_player_spells = max_p_sp
			engine.spells_cast_this_turn = 0
			engine.spells_cast_by_player_this_turn = {1: 0, 2: 0, 3: 0, 4: 0}
			engine.draws_by_player_this_turn = {1: 0, 2: 0, 3: 0, 4: 0}
			engine.noncreature_spells_cast_by_player_this_turn = {1: 0, 2: 0, 3: 0, 4: 0}
			engine._counted_cast_spell_ids.clear()
			if "delayed_spell_copy_triggers" in engine:
				engine.delayed_spell_copy_triggers.clear()
			for eot_c in engine.battlefield_non_lands + engine.battlefield_lands:
				if is_instance_valid(eot_c):
					if eot_c.has_meta("exile_on_death_until_eot"): eot_c.remove_meta("exile_on_death_until_eot")
					if eot_c.has_meta("lost_indestructible_until_eot"): eot_c.remove_meta("lost_indestructible_until_eot")
					if eot_c.has_meta("temp_granted_abilities"): eot_c.remove_meta("temp_granted_abilities")
					if eot_c.has_meta("combat_damage_prevent_draw_eot"): eot_c.remove_meta("combat_damage_prevent_draw_eot")
			if not extra_turn_queue.is_empty():
				active_player_id = int(extra_turn_queue.pop_front())
			else:
				active_player_id = get_next_player_id(active_player_id)
			priority_player_id = active_player_id
			if active_player_id == engine.starting_player_id:
				turn_number += 1
			current_turn_phase = TurnPhase.UNTAP
			engine.land_played_this_turn = false
			engine.lands_played_this_turn = 0
			# CR 702.26 Phasing happens during Untap before untapping
			var to_phase_out: Array[Node3D] = []
			var to_phase_in: Array[Node3D] = []
			for pc in engine.battlefield_non_lands + engine.battlefield_lands:
				if not is_instance_valid(pc): continue
				if engine.get_card_controller_id(pc) != active_player_id: continue
				if pc.has_meta("phased_out") and bool(pc.get_meta("phased_out")):
					to_phase_in.append(pc)
				elif "parsed_abilities" in pc and bool(pc.parsed_abilities.get("has_phasing", false)):
					to_phase_out.append(pc)
			for po in to_phase_out:
				po.set_meta("phased_out", true)
				po.visible = false
				if "attachments" in po:
					for att_o in po.attachments:
						if is_instance_valid(att_o):
							att_o.set_meta("phased_out", true)
							att_o.visible = false
			for pi in to_phase_in:
				pi.remove_meta("phased_out")
				pi.visible = true
				if "attachments" in pi:
					for att_i in pi.attachments:
						if is_instance_valid(att_i):
							att_i.remove_meta("phased_out")
							att_i.visible = true
			engine.zone_manager.untap_all(active_player_id)
			if engine.player_statuses.has(active_player_id):
				(engine.player_statuses[active_player_id] as Array).erase("Protected")
				(engine.player_statuses[active_player_id] as Array).erase("Life Locked")
			for other_pid in [1, 2, 3, 4]:
				if other_pid == active_player_id: continue
				for sb in engine.battlefield_non_lands + engine.battlefield_lands:
					if is_instance_valid(sb) and engine.get_card_controller_id(sb) == other_pid:
						var sb_ol := str(MagicRules.get_card_attribute(sb.card_data, "oracle_text", "")).to_lower()
						if "each other player's untap step" in sb_ol and "untap" in sb_ol:
							engine.zone_manager.untap_all(other_pid)
							break
			if _get_eb(): _get_eb().notify_turn(active_player_id, turn_number)

	engine.event_ledger.log_event(GameEventLedger.EventType.PHASE_CHANGED, {
		"new_phase": current_turn_phase,
		"active_player_id": active_player_id,
		"turn_number": turn_number
	})

	engine.combat_manager.process_combat_step(current_turn_phase)
	if _get_eb(): _get_eb().notify_phase(current_turn_phase)
	engine.run_state_based_actions()

func _has_upkeep_or_draw_trigger(phase: TurnPhase) -> bool:
	var all_permanents: Array = engine.battlefield_lands + engine.battlefield_non_lands
	for perm in all_permanents:
		if not is_instance_valid(perm): continue
		var oracle: String = str(MagicRules.get_card_attribute(perm.card_data, "oracle_text", "")).to_lower()
		if phase == TurnPhase.UPKEEP and ("beginning of your upkeep" in oracle or "beginning of each upkeep" in oracle):
			return true
		if phase == TurnPhase.DRAW_STEP and ("whenever you draw" in oracle or "beginning of your draw" in oracle or "beginning of each player's draw" in oracle or "beginning of each opponent's draw" in oracle or "draw step" in oracle):
			return true
	return false

func _get_undeclared_must_attack_creatures(pid: int) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not engine: return out
	for card in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(card) or not card.is_on_battlefield: continue
		if engine.get_card_controller_id(card) != pid: continue
		if not MagicRules.is_creature(card.card_data, 0, card): continue
		if card.is_tapped or bool(card.get("is_attacking")): continue
		if card.has_method("has_keyword") and bool(card.has_keyword("defender")): continue
		if CombatManager.is_creature_cant_attack(card): continue
		var has_haste: bool = card.has_method("has_keyword") and bool(card.has_keyword("haste"))
		if card.has_summoning_sickness and not has_haste: continue
		var is_goaded: bool = ("goaded_by_player_id" in card) and int(card.goaded_by_player_id) > 0
		var ol := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_lower()
		var must_atk: bool = is_goaded or ("attacks each combat if able" in ol) or ("must attack each combat if able" in ol)
		if must_atk:
			out.append(card)
	return out

func _has_eligible_attackers(pid: int) -> bool:
	for card in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(card) or not card.is_on_battlefield: continue
		if engine.get_card_controller_id(card) != pid: continue
		if not MagicRules.is_creature(card.card_data, 0, card): continue
		if card.is_tapped: continue
		if card.has_method("has_keyword") and bool(card.has_keyword("defender")): continue
		if CombatManager.is_creature_cant_attack(card): continue
		var has_haste: bool = card.has_method("has_keyword") and bool(card.has_keyword("haste"))
		if not card.has_summoning_sickness or has_haste:
			return true
	return false

func _has_beginning_of_combat_trigger() -> bool:
	for perm in engine.battlefield_lands + engine.battlefield_non_lands:
		if not is_instance_valid(perm) or not perm.has_method("get_triggered_abilities"): continue
		var perm_owner: int = engine.get_card_owner_id(perm)
		var boc_trigs: Array = perm.get_triggered_abilities().duplicate()
		if perm.has_meta("is_commander") and bool(perm.get_meta("is_commander")) and MagicRules.is_creature(perm.card_data, 0, perm):
			for bg in engine.battlefield_lands + engine.battlefield_non_lands:
				if is_instance_valid(bg) and bg != perm and engine.get_card_owner_id(bg) == perm_owner and "parsed_abilities" in bg:
					for gca in bg.parsed_abilities.get("granted_commander_abilities", []):
						for g_tr in gca.get("triggered_abilities", []):
							boc_trigs.append(g_tr)
		for trig in boc_trigs:
			var ev := str(trig.get("trigger_event_raw", "")).to_lower()
			if "beginning of" in ev and "combat" in ev:
				if ("on your turn" in ev or "your combat" in ev) and perm_owner != active_player_id:
					continue
				if "opponent" in ev and perm_owner == active_player_id:
					continue
				return true
	return false
