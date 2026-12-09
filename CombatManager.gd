class_name CombatManager
extends Node

func _get_eb() -> Node:
	return get_node_or_null("/root/EventBus")


var engine: Node = null
var selected_blocker: Node3D = null
var pending_attacker: Node3D = null
var blocker_damage_order: Dictionary = {}
var combat_lunge_resolving: bool = false

func setup(main_engine: Node) -> void:
	engine = main_engine

static func can_creature_attack_with_ascend(card_node: Node3D, pid: int, eng: Node) -> bool:
	if not is_instance_valid(card_node) or eng == null: return true
	var ol := OracleParser.get_active_oracle_text_for_permanent(card_node).to_lower()
	if ("can't attack or block unless you have the city's blessing" in ol or "can't attack unless you have the city's blessing" in ol):
		return "City's Blessing" in eng.player_statuses.get(pid, [])
	return true

static func can_creature_block_with_ascend(card_node: Node3D, pid: int, eng: Node) -> bool:
	if not is_instance_valid(card_node) or eng == null: return true
	var ol := OracleParser.get_active_oracle_text_for_permanent(card_node).to_lower()
	if ("can't attack or block unless you have the city's blessing" in ol or "can't block unless you have the city's blessing" in ol):
		return "City's Blessing" in eng.player_statuses.get(pid, [])
	return true

static func is_creature_cant_attack(card_node: Node3D) -> bool:
	if not is_instance_valid(card_node): return false
	if (card_node.has_meta("cant_attack_until_eot") and bool(card_node.get_meta("cant_attack_until_eot"))) or (card_node.has_meta("cant_attack") and bool(card_node.get_meta("cant_attack"))):
		return true
	var atts: Variant = card_node.get("attachments")
	if atts is Array:
		for att in atts:
			if not is_instance_valid(att): continue
			if att.has_meta("phased_out") and bool(att.get_meta("phased_out")): continue
			if "abilities_removed" in att and bool(att.abilities_removed): continue
			var att_ol := OracleParser.get_active_oracle_text_for_permanent(att).to_lower()
			if ("can't attack" in att_ol or "cannot attack" in att_ol) and not ("unless" in att_ol) and not ("alone" in att_ol):
				return true
	if not ("abilities_removed" in card_node and bool(card_node.abilities_removed)):
		var ol := OracleParser.get_active_oracle_text_for_permanent(card_node).to_lower()
		for ln in ol.split("\n"):
			if ("can't attack" in ln or "cannot attack" in ln) and not ("unless" in ln) and not ("alone" in ln) and not ("you control" in ln):
				return true
	return false

static func is_creature_cant_block(card_node: Node3D) -> bool:
	if not is_instance_valid(card_node): return false
	if (card_node.has_meta("cant_block_until_eot") and bool(card_node.get_meta("cant_block_until_eot"))) or (card_node.has_meta("cant_block") and bool(card_node.get_meta("cant_block"))):
		return true
	var atts: Variant = card_node.get("attachments")
	if atts is Array:
		for att in atts:
			if not is_instance_valid(att): continue
			if att.has_meta("phased_out") and bool(att.get_meta("phased_out")): continue
			if "abilities_removed" in att and bool(att.abilities_removed): continue
			var att_ol := OracleParser.get_active_oracle_text_for_permanent(att).to_lower()
			if ("can't block" in att_ol or "can't attack or block" in att_ol or "cannot block" in att_ol) and not ("unless" in att_ol) and not ("alone" in att_ol):
				return true
	if not ("abilities_removed" in card_node and bool(card_node.abilities_removed)):
		var ol := OracleParser.get_active_oracle_text_for_permanent(card_node).to_lower()
		for ln in ol.split("\n"):
			if ("can't block" in ln or "can't attack or block" in ln or "cannot block" in ln) and not ("unless" in ln) and not ("alone" in ln) and not ("you control" in ln):
				return true
	return false

func has_attackers_declared() -> bool:
	for card in engine.battlefield_non_lands + engine.battlefield_lands:
		if is_instance_valid(card) and bool(card.get("is_attacking")):
			return true
	return false

func process_combat_step(phase: int) -> void:
	match phase:
		TurnManager.TurnPhase.COMBAT_BEGIN:
			selected_blocker = null
		TurnManager.TurnPhase.COMBAT_DECLARE_BLOCKERS:
			selected_blocker = null
			_apply_declare_attackers_triggers()
		TurnManager.TurnPhase.COMBAT_DAMAGE:
			selected_blocker = null
			_resolve_combat_damage()
		TurnManager.TurnPhase.COMBAT_END:
			_cleanup_combat_declarations()

func handle_declare_attacker_key(card_node: Node3D, cycle_target: bool = false) -> bool:
	if not is_instance_valid(card_node) or not card_node.is_on_battlefield:
		return false
	if not MagicRules.is_creature(card_node.card_data, 0, card_node):
		return false
	if engine.get_card_owner_id(card_node) != engine.turn_manager.active_player_id:
		return false

	# Shift+A on an already-attacking creature cycles target opponent (P2 -> P3 -> P4)
	if cycle_target and bool(card_node.get("is_attacking")):
		var cur_target: int = int(card_node.get("attacking_target_player_id"))
		var next_target: int = (cur_target % 4) + 1
		if next_target == engine.turn_manager.active_player_id:
			next_target = (next_target % 4) + 1
		card_node.set("attacking_target_player_id", next_target)
		if card_node.has_method("set_combat_status"):
			card_node.set_combat_status("ATK -> %s" % engine.get_player_display_name(next_target))
		if _get_eb(): _get_eb().combat_declared.emit(card_node, next_target)
		return true

	var toggling_on: bool = not bool(card_node.get("is_attacking"))
	if toggling_on:
		if card_node.is_tapped:
			return true
		var has_def: bool = card_node.has_method("has_keyword") and bool(card_node.has_keyword("defender"))
		var ol_def: String = str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "")).to_lower()
		if has_def and not ("as though it didn't have defender" in ol_def):
			return true
		var has_haste: bool = card_node.has_method("has_keyword") and bool(card_node.has_keyword("haste"))
		if card_node.has_summoning_sickness and not has_haste:
			return true
		if not can_creature_attack_with_ascend(card_node, engine.get_card_controller_id(card_node), engine):
			if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
				engine.hud_manager.show_toast("Cannot attack without the City's Blessing (Ascend).", Color(0.95, 0.72, 0.35, 1.0))
			return true
		if is_creature_cant_attack(card_node):
			if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
				engine.hud_manager.show_toast("%s can't attack." % str(card_node.card_data.get("name", "Creature")), Color(0.95, 0.45, 0.35, 1.0))
			return true

	var active_p: int = engine.turn_manager.active_player_id
	var goaded_by: int = int(card_node.get("goaded_by_player_id")) if "goaded_by_player_id" in card_node else 0
	var default_opp: int = (active_p % 4) + 1
	for cand_opp in [1, 2, 3, 4]:
		var p_cand: int = ((active_p + cand_opp - 1) % 4) + 1
		if p_cand != active_p and not engine.is_player_eliminated(p_cand) and p_cand != goaded_by:
			default_opp = p_cand
			break
	if toggling_on:
		var tax_total := _get_attack_tax_for_defender(default_opp)
		if tax_total > 0 and not engine.can_pay_and_drain_cost("{%d}" % tax_total, active_p):
			if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
				engine.hud_manager.show_toast("Cannot attack P%d — requires paying {%d} tax" % [default_opp, tax_total])
			return true
	card_node.set("is_attacking", toggling_on)
	card_node.set("attacking_target_player_id", default_opp)

	if card_node.has_method("set_combat_status"):
		card_node.set_combat_status(("ATK -> %s" % engine.get_player_display_name(default_opp)) if toggling_on else "")

	var has_vigilance: bool = card_node.has_method("has_keyword") and bool(card_node.has_keyword("vigilance"))
	if toggling_on and not has_vigilance and not card_node.is_tapped:
		card_node.toggle_tap()
	elif not toggling_on and not has_vigilance and card_node.is_tapped:
		card_node.toggle_tap()
	if not toggling_on:
		if card_node.has_meta("attack_target_perm"): card_node.remove_meta("attack_target_perm")
		if pending_attacker == card_node: pending_attacker = null

	if toggling_on:
		if _get_eb(): _get_eb().combat_declared.emit(card_node, default_opp)

	engine.zone_manager.update_battlefield_positions(true)
	if _get_eb(): _get_eb().notify_phase(engine.turn_manager.current_turn_phase)
	return true

func handle_declare_blocker_click(card_node: Node3D) -> bool:
	if not is_instance_valid(card_node):
		return false

	if selected_blocker == null:
		if MagicRules.is_creature(card_node.card_data, 0, card_node) and engine.get_card_owner_id(card_node) != engine.turn_manager.active_player_id and not card_node.is_tapped:
			if bool(card_node.get("is_blocking")):
				card_node.set("is_blocking", false)
				card_node.set("blocking_target_creature", null)
				if card_node.has_method("set_combat_status"): card_node.set_combat_status("")
				if _get_eb(): _get_eb().notify_phase(engine.turn_manager.current_turn_phase)
				return true
			selected_blocker = card_node
			if card_node.has_method("set_highlight"):
				card_node.set_highlight(true)
			return true
		return false

	if card_node == selected_blocker:
		selected_blocker.set_highlight(false)
		selected_blocker = null
		return true

	if bool(card_node.get("is_attacking")) and int(card_node.get("attacking_target_player_id")) == engine.get_card_owner_id(selected_blocker):
		var max_blk_one := "can't be blocked by more than one creature" in str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "")).to_lower()
		for p_mb in engine.battlefield_non_lands + engine.battlefield_lands:
			if is_instance_valid(p_mb) and p_mb.is_on_battlefield:
				var ol_mb := OracleParser.get_active_oracle_text_for_permanent(p_mb).to_lower()
				if "no more than one creature can block" in ol_mb or "only one creature can block" in ol_mb:
					max_blk_one = true; break
		if max_blk_one:
			var already_blk := false
			for b_chk in engine.battlefield_non_lands + engine.battlefield_lands:
				if is_instance_valid(b_chk) and bool(b_chk.get("is_blocking")) and b_chk.get("blocking_target_creature") == card_node:
					already_blk = true; break
			if already_blk:
				if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
					engine.hud_manager.show_toast("Only one creature can block this attacker!", Color(1.0, 0.55, 0.30, 1.0))
				selected_blocker.set_highlight(false)
				selected_blocker = null
				return true
		var evasion_ok := can_creature_block(card_node, selected_blocker)
		if evasion_ok:
			selected_blocker.set("is_blocking", true)
			selected_blocker.set("blocking_target_creature", card_node)
			if card_node.has_method("has_custom_status") and bool(card_node.has_custom_status("Ring-bearer")):
				var rb_c_id: int = engine.get_card_controller_id(card_node)
				if int(engine.player_counters.get(rb_c_id, {}).get("ring", 0)) >= 3:
					selected_blocker.set_meta("sacrifice_at_eoc", true)
			if selected_blocker.has_method("set_combat_status"):
				var badge_tag: String = get_combat_badge_tag(card_node, selected_blocker)
				selected_blocker.set_combat_status(badge_tag)
			if _get_eb(): _get_eb().blocker_declared.emit(selected_blocker, card_node)
		selected_blocker.set_highlight(false)
		selected_blocker = null
		if _get_eb(): _get_eb().notify_phase(engine.turn_manager.current_turn_phase)
		return true

	return false

func _resolve_combat_damage() -> void:
	var blockers_by_attacker := {}
	for card in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(card): continue
		if bool(card.get("is_blocking")) and card.get("blocking_target_creature") != null:
			var atk: Node3D = card.get("blocking_target_creature")
			if is_instance_valid(atk):
				if not blockers_by_attacker.has(atk):
					blockers_by_attacker[atk] = []
				blockers_by_attacker[atk].append(card)
				if atk.has_method("has_custom_status") and bool(atk.has_custom_status("Ring-bearer")):
					var rb_c2: int = engine.get_card_controller_id(atk)
					if int(engine.player_counters.get(rb_c2, {}).get("ring", 0)) >= 3:
						card.set_meta("sacrifice_at_eoc", true)

	# Menace check: if an attacker with Menace has only 1 blocker, treat it as unblocked
	for atk in blockers_by_attacker.keys():
		if is_instance_valid(atk) and atk.has_method("has_keyword") and bool(atk.has_keyword("menace")):
			var blks: Array = blockers_by_attacker[atk]
			if blks.size() == 1:
				var invalid_blk: Node3D = blks[0]
				if is_instance_valid(invalid_blk):
					invalid_blk.set("is_blocking", false)
					invalid_blk.set("blocking_target_creature", null)
					if invalid_blk.has_method("set_combat_status"): invalid_blk.set_combat_status("")
				blockers_by_attacker.erase(atk)

	for atk in blockers_by_attacker.keys():
		if blocker_damage_order.has(atk):
			var ordered: Array = blocker_damage_order[atk]
			var cur_list: Array = blockers_by_attacker[atk]
			var sorted_blks: Array = []
			for ob in ordered:
				if ob in cur_list: sorted_blks.append(ob)
			for rem in cur_list:
				if not (rem in sorted_blks): sorted_blks.append(rem)
			blockers_by_attacker[atk] = sorted_blks

	var max_lunge_dur: float = _trigger_combat_lunges(blockers_by_attacker)
	if DisplayServer.get_name() != "headless" and max_lunge_dur > 0.0 and is_instance_valid(engine) and engine.is_inside_tree() and bool(engine.get("game_started")):
		combat_lunge_resolving = true
		engine.get_tree().create_timer(max_lunge_dur).timeout.connect(func():
			combat_lunge_resolving = false
			if not is_instance_valid(engine) or not bool(engine.get("game_started")):
				return
			_apply_combat_damage_passes(blockers_by_attacker)
			if engine.turn_manager and engine.turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DAMAGE:
				if engine.ai_controller and engine.ai_controller.should_ai_act_on_priority(engine.turn_manager.priority_player_id):
					engine.ai_controller.schedule_ai_action(engine.turn_manager.priority_player_id)
				else:
					engine.turn_manager._schedule_paced_auto_pass()
		)
	else:
		_apply_combat_damage_passes(blockers_by_attacker)

func _apply_combat_damage_passes(blockers_by_attacker: Dictionary) -> void:
	var dmg_totals: Dictionary = {}
	var gain_totals: Dictionary = {}
	engine.set("suppress_combat_damage_popups", true)
	# Step 1: First Strike / Double Strike
	_execute_combat_damage_pass(blockers_by_attacker, true, dmg_totals, gain_totals)
	engine.run_state_based_actions()

	# Step 2: Normal Combat Damage
	_execute_combat_damage_pass(blockers_by_attacker, false, dmg_totals, gain_totals)
	engine.set("suppress_combat_damage_popups", false)
	for tgt_k in dmg_totals.keys():
		var tot: int = int(dmg_totals[tgt_k])
		if tot > 0 and engine.has_method("spawn_floating_3d_text"):
			if tgt_k is int or (tgt_k is Node3D and is_instance_valid(tgt_k)):
				engine.spawn_floating_3d_text(tgt_k, "-%d" % tot, Color(1.0, 0.35, 0.25))
	for gain_pid in gain_totals.keys():
		var g_tot: int = int(gain_totals[gain_pid])
		if g_tot > 0 and engine.has_method("spawn_floating_3d_text"):
			engine.spawn_floating_3d_text(int(gain_pid), "+%d" % g_tot, Color(0.35, 0.95, 0.45))
	engine.run_state_based_actions()

func _trigger_combat_lunges(blockers_by_attacker: Dictionary) -> float:
	var max_dur: float = 0.0
	var played_player_atk_sfx := false
	var played_creat_atk_sfx := false
	if not is_instance_valid(engine) or not engine.is_inside_tree():
		return 0.0
	var eb_sfx: Node = engine.get_node_or_null("/root/EventBus")
	for attacker in (engine.battlefield_non_lands + engine.battlefield_lands).duplicate():
		if not is_instance_valid(attacker) or not attacker.is_on_battlefield: continue
		if not bool(attacker.get("is_attacking")): continue
		var blockers: Array = blockers_by_attacker.get(attacker, [])
		var alive_blockers: Array = []
		for b in blockers:
			if is_instance_valid(b) and b.is_on_battlefield:
				alive_blockers.append(b)
		if attacker.dynamic_power > 0:
			if alive_blockers.is_empty():
				var target_pw: Variant = attacker.get_meta("attacking_target_planeswalker") if attacker.has_meta("attacking_target_planeswalker") else null
				if target_pw is Node3D and is_instance_valid(target_pw) and bool(target_pw.get("is_on_battlefield")):
					max_dur = maxf(max_dur, _start_lunge_only(attacker, target_pw))
					if not played_player_atk_sfx and eb_sfx and eb_sfx.has_method("play_sfx"):
						eb_sfx.play_sfx("creature_attack_player")
						played_player_atk_sfx = true
				else:
					var target_pid: int = int(attacker.get("attacking_target_player_id"))
					if target_pid > 0:
						max_dur = maxf(max_dur, _start_lunge_only(attacker, target_pid))
						if not played_player_atk_sfx and eb_sfx and eb_sfx.has_method("play_sfx"):
							eb_sfx.play_sfx("creature_attack_player")
							played_player_atk_sfx = true
			else:
				for blocker in alive_blockers:
					if blocker.dynamic_power > 0:
						max_dur = maxf(max_dur, _start_clash_lunge_only(attacker, blocker))
					else:
						max_dur = maxf(max_dur, _start_lunge_only(attacker, blocker))
					if not played_creat_atk_sfx and eb_sfx and eb_sfx.has_method("play_sfx"):
						eb_sfx.play_sfx("creature_attack_creature")
						played_creat_atk_sfx = true
		else:
			for blocker in alive_blockers:
				if blocker.dynamic_power > 0:
					max_dur = maxf(max_dur, _start_lunge_only(blocker, attacker))
					if not played_creat_atk_sfx and eb_sfx and eb_sfx.has_method("play_sfx"):
						eb_sfx.play_sfx("creature_attack_creature")
						played_creat_atk_sfx = true
	return max_dur

func _start_clash_lunge_only(attacker: Node3D, blocker: Node3D) -> float:
	if not is_instance_valid(attacker) or not is_instance_valid(blocker): return 0.0
	var mid_pos := (attacker.global_position + blocker.global_position) * 0.5
	var d1: float = float(attacker.play_attack_lunge(mid_pos, 0.0)) if attacker.has_method("play_attack_lunge") else 0.0
	var d2: float = float(blocker.play_attack_lunge(mid_pos, 0.0)) if blocker.has_method("play_attack_lunge") else 0.0
	return maxf(d1, d2)

func _start_lunge_only(attacker: Node3D, target_val: Variant) -> float:
	if not is_instance_valid(attacker) or not engine: return 0.0
	if engine.has_method("_resolve_target_world_pos"):
		var tgt_pos: Variant = engine._resolve_target_world_pos(target_val)
		if tgt_pos is Vector3 and attacker.has_method("play_attack_lunge"):
			return float(attacker.play_attack_lunge(tgt_pos as Vector3))
	return 0.0

func _execute_combat_damage_pass(blockers_by_attacker: Dictionary, first_strike_pass: bool, dmg_totals: Dictionary = {}, gain_totals: Dictionary = {}) -> void:
	for attacker in (engine.battlefield_non_lands + engine.battlefield_lands).duplicate():
		if not is_instance_valid(attacker) or not attacker.is_on_battlefield: continue
		if not bool(attacker.get("is_attacking")): continue

		var atk_has_fs: bool = attacker.has_method("has_keyword") and bool(attacker.has_keyword("first strike"))
		var atk_has_ds: bool = attacker.has_method("has_keyword") and bool(attacker.has_keyword("double strike"))
		var attacker_strikes: bool = (atk_has_fs or atk_has_ds) if first_strike_pass else (not atk_has_fs or atk_has_ds)

		var blockers: Array = blockers_by_attacker.get(attacker, [])
		var alive_blockers: Array = []
		for b in blockers:
			if is_instance_valid(b) and b.is_on_battlefield:
				alive_blockers.append(b)

		var atk_dmg_val: int = _get_combat_damage_stat(attacker)
		if attacker_strikes and atk_dmg_val > 0:
			if alive_blockers.is_empty():
				var target_pw: Variant = attacker.get_meta("attacking_target_planeswalker") if attacker.has_meta("attacking_target_planeswalker") else null
				if target_pw is Node3D and is_instance_valid(target_pw) and bool(target_pw.get("is_on_battlefield")):
					_trigger_impact_only_vfx(target_pw)
					_deal_combat_damage_to_planeswalker(attacker, target_pw as Node3D, atk_dmg_val, dmg_totals, gain_totals)
				else:
					var target_pid: int = int(attacker.get("attacking_target_player_id"))
					if target_pid > 0:
						_trigger_impact_only_vfx(target_pid)
						_deal_combat_damage_to_player(attacker, target_pid, atk_dmg_val, dmg_totals, gain_totals)
			else:
				if blocker_damage_order.has(attacker):
					var ord_arr: Array = blocker_damage_order[attacker]
					alive_blockers.sort_custom(func(a: Node3D, b: Node3D) -> bool:
						var ia := ord_arr.find(a)
						var ib := ord_arr.find(b)
						if ia != -1 and ib != -1: return ia < ib
						if ia != -1: return true
						if ib != -1: return false
						return a.dynamic_toughness < b.dynamic_toughness
					)
				var remaining_dmg: int = atk_dmg_val
				var atk_deathtouch: bool = attacker.has_method("has_keyword") and bool(attacker.has_keyword("deathtouch"))
				var atk_trample: bool = attacker.has_method("has_keyword") and bool(attacker.has_keyword("trample"))
				for blocker in alive_blockers:
					if remaining_dmg <= 0: break
					var lethal_needed: int = 1 if atk_deathtouch else max(0, blocker.dynamic_toughness - blocker.marked_damage)
					var assigned: int = min(remaining_dmg, lethal_needed) if lethal_needed > 0 else 0
					if blocker == alive_blockers[-1] and not atk_trample:
						assigned = remaining_dmg
					if assigned > 0:
						var blk_fs_chk: bool = blocker.has_method("has_keyword") and bool(blocker.has_keyword("first strike"))
						var blk_ds_chk: bool = blocker.has_method("has_keyword") and bool(blocker.has_keyword("double strike"))
						var blk_strikes_now: bool = ((blk_fs_chk or blk_ds_chk) if first_strike_pass else (not blk_fs_chk or blk_ds_chk)) and blocker.dynamic_power > 0
						if blk_strikes_now:
							_trigger_clash_impact_only_vfx(attacker, blocker)
						else:
							_trigger_impact_only_vfx(blocker)
						_deal_combat_damage_to_creature(attacker, blocker, assigned, dmg_totals, gain_totals)
						remaining_dmg -= assigned
				if remaining_dmg > 0 and atk_trample:
					var t_pw: Variant = attacker.get_meta("attacking_target_planeswalker") if attacker.has_meta("attacking_target_planeswalker") else null
					if t_pw is Node3D and is_instance_valid(t_pw) and bool(t_pw.get("is_on_battlefield")):
						_deal_combat_damage_to_planeswalker(attacker, t_pw as Node3D, remaining_dmg, dmg_totals, gain_totals)
					else:
						var target_pid: int = int(attacker.get("attacking_target_player_id"))
						if target_pid > 0:
							_deal_combat_damage_to_player(attacker, target_pid, remaining_dmg, dmg_totals, gain_totals)

		for blocker in alive_blockers:
			var blk_has_fs: bool = blocker.has_method("has_keyword") and bool(blocker.has_keyword("first strike"))
			var blk_has_ds: bool = blocker.has_method("has_keyword") and bool(blocker.has_keyword("double strike"))
			var blocker_strikes: bool = (blk_has_fs or blk_has_ds) if first_strike_pass else (not blk_has_fs or blk_has_ds)
			var blk_dmg_val: int = _get_combat_damage_stat(blocker)
			if blocker_strikes and blk_dmg_val > 0:
				if not (attacker_strikes and atk_dmg_val > 0):
					_trigger_impact_only_vfx(attacker)
				_deal_combat_damage_to_creature(blocker, attacker, blk_dmg_val, dmg_totals, gain_totals)

func _trigger_clash_impact_only_vfx(attacker: Node3D, blocker: Node3D) -> void:
	if not is_instance_valid(attacker) or not is_instance_valid(blocker) or not engine: return
	var mid_pos := (attacker.global_position + blocker.global_position) * 0.5
	if engine.has_method("spawn_impact_vfx"):
		engine.spawn_impact_vfx(mid_pos, Color(1.0, 0.58, 0.18, 1.0), 1.05)
	if attacker.has_method("play_damage_flash"): attacker.play_damage_flash()
	if blocker.has_method("play_damage_flash"): blocker.play_damage_flash()

func _trigger_impact_only_vfx(target_val: Variant) -> void:
	if not engine: return
	if engine.has_method("_resolve_target_world_pos"):
		var tgt_pos: Variant = engine._resolve_target_world_pos(target_val)
		if tgt_pos is Vector3 and engine.has_method("spawn_impact_vfx"):
			engine.spawn_impact_vfx(tgt_pos as Vector3, Color(1.0, 0.52, 0.16, 1.0), 0.95)
	if target_val is Node3D and is_instance_valid(target_val) and target_val.has_method("play_damage_flash"):
		target_val.play_damage_flash()

func _trigger_clash_lunge_vfx(attacker: Node3D, blocker: Node3D) -> void:
	if not is_instance_valid(attacker) or not is_instance_valid(blocker) or not engine: return
	var mid_pos := (attacker.global_position + blocker.global_position) * 0.5
	if attacker.has_method("play_attack_lunge"):
		attacker.play_attack_lunge(mid_pos, 0.0)
	if blocker.has_method("play_attack_lunge"):
		blocker.play_attack_lunge(mid_pos, 0.0)
	if engine.has_method("spawn_impact_vfx"):
		engine.spawn_impact_vfx(mid_pos, Color(1.0, 0.58, 0.18, 1.0), 1.05)
	if attacker.has_method("play_damage_flash"): attacker.play_damage_flash()
	if blocker.has_method("play_damage_flash"): blocker.play_damage_flash()

func _trigger_attack_lunge_vfx(attacker: Node3D, target_val: Variant) -> void:
	if not is_instance_valid(attacker) or not engine: return
	if engine.has_method("_resolve_target_world_pos"):
		var tgt_pos: Variant = engine._resolve_target_world_pos(target_val)
		if tgt_pos is Vector3:
			if attacker.has_method("play_attack_lunge"):
				attacker.play_attack_lunge(tgt_pos as Vector3)
			if engine.has_method("spawn_impact_vfx"):
				engine.spawn_impact_vfx(tgt_pos as Vector3, Color(1.0, 0.52, 0.16, 1.0), 0.95)
	if target_val is Node3D and is_instance_valid(target_val):
		if target_val.has_method("play_damage_flash"):
			target_val.play_damage_flash()

func _deal_combat_damage_to_creature(source: Node3D, target: Node3D, amount: int, dmg_totals: Dictionary = {}, gain_totals: Dictionary = {}) -> void:
	amount = RulesReplacementAndStatic.apply_damage_replacements(source, target, amount, true, engine)
	if amount <= 0: return
	if MagicRules.has_protection_from(target, source) and not MagicRules.is_damage_unpreventable(source, engine): return
	var absorb_n: int = int(target.parsed_abilities.get("kw_numbers", {}).get("absorb", 0)) if "parsed_abilities" in target else 0
	if absorb_n > 0:
		amount = maxi(0, amount - absorb_n)
		if amount <= 0: return
	var src_ol := str(MagicRules.get_card_attribute(source.card_data, "oracle_text", "")).to_lower()
	if (source.has_method("has_keyword") and (bool(source.has_keyword("infect")) or bool(source.has_keyword("wither")))) or "infect" in src_ol or "wither" in src_ol:
		if target.has_method("modify_counters"):
			target.modify_counters(-amount)
	else:
		target.marked_damage += amount
	if source.has_method("has_keyword") and bool(source.has_keyword("deathtouch")):
		target.has_deathtouch_damage = true
	target.refresh_visual_status()
	dmg_totals[target] = int(dmg_totals.get(target, 0)) + amount
	if _get_eb(): _get_eb().damage_dealt.emit(source, target, amount)
	if source.has_method("has_keyword") and bool(source.has_keyword("lifelink")):
		var ll_pid: int = engine.get_card_owner_id(source)
		engine.modify_life(ll_pid, amount)
		gain_totals[ll_pid] = int(gain_totals.get(ll_pid, 0)) + amount

func _deal_combat_damage_to_planeswalker(source: Node3D, pw: Node3D, amount: int, dmg_totals: Dictionary = {}, gain_totals: Dictionary = {}) -> void:
	amount = RulesReplacementAndStatic.apply_damage_replacements(source, pw, amount, true, engine)
	if amount <= 0 or not is_instance_valid(pw): return
	if MagicRules.has_protection_from(pw, source) and not MagicRules.is_damage_unpreventable(source, engine): return
	if pw.has_method("modify_named_counter"):
		if MagicRules.is_battle(pw.card_data):
			pw.modify_named_counter("defense", -amount)
		else:
			pw.modify_named_counter("loyalty", -amount)
	dmg_totals[pw] = int(dmg_totals.get(pw, 0)) + amount
	if _get_eb(): _get_eb().damage_dealt.emit(source, pw, amount)
	if source.has_method("has_keyword") and bool(source.has_keyword("lifelink")):
		var ll_pid: int = engine.get_card_owner_id(source)
		engine.modify_life(ll_pid, amount)
		gain_totals[ll_pid] = int(gain_totals.get(ll_pid, 0)) + amount

func _deal_combat_damage_to_player(source: Node3D, target_pid: int, amount: int, dmg_totals: Dictionary = {}, gain_totals: Dictionary = {}) -> void:
	amount = RulesReplacementAndStatic.apply_damage_replacements(source, target_pid, amount, true, engine)
	if amount <= 0 or target_pid <= 0 or target_pid == engine.get_card_owner_id(source): return
	if is_instance_valid(source) and source.has_meta("combat_damage_prevent_draw_eot"):
		var cpd: Dictionary = source.get_meta("combat_damage_prevent_draw_eot")
		var draw_amt: int = (amount / 2) if bool(cpd.get("half", false)) else amount
		var src_ctrl_d: int = engine.get_card_controller_id(source)
		if draw_amt > 0 and engine.zone_manager:
			for _di in range(draw_amt):
				if src_ctrl_d == engine.local_player_id: engine.zone_manager.draw_card()
				else: engine.zone_manager.draw_opponent_card(src_ctrl_d)
			if bool(cpd.get("draw_both", false)) and target_pid != src_ctrl_d:
				for _dj in range(draw_amt):
					if target_pid == engine.local_player_id: engine.zone_manager.draw_card()
					else: engine.zone_manager.draw_opponent_card(target_pid)
		return
	var src_ctrl_p: int = engine.get_card_controller_id(source)
	if "combat_damage_subtypes_by_player" in engine:
		if not engine.combat_damage_subtypes_by_player.has(src_ctrl_p):
			engine.combat_damage_subtypes_by_player[src_ctrl_p] = []
		var sub_arr: Array = engine.combat_damage_subtypes_by_player[src_ctrl_p]
		if source.has_method("has_keyword") and bool(source.has_keyword("changeling")):
			if not ("*" in sub_arr): sub_arr.append("*")
		var s_tl_p := MagicRules.get_card_type_line(source.card_data).to_lower()
		if "combat_damage_assassin_or_cmdr" in engine and ("assassin" in s_tl_p or (source.has_meta("is_commander") and bool(source.get_meta("is_commander")))):
			engine.combat_damage_assassin_or_cmdr[src_ctrl_p] = true
		if "—" in s_tl_p:
			for sw in s_tl_p.split("—")[1].strip_edges().split(" ", false):
				var st_clean := sw.strip_edges()
				if not st_clean.is_empty() and not (st_clean in sub_arr): sub_arr.append(st_clean)
	if source.has_meta("cipher_encoded_cards") and engine.has_method("_trigger_cipher_encoded"):
		for c_enc in (source.get_meta("cipher_encoded_cards") as Array).duplicate():
			if c_enc is Node3D and is_instance_valid(c_enc):
				engine._trigger_cipher_encoded(c_enc as Node3D, src_ctrl_p)
	var src_ol := str(MagicRules.get_card_attribute(source.card_data, "oracle_text", "")).to_lower()
	var has_infect := (source.has_method("has_keyword") and bool(source.has_keyword("infect"))) or "infect" in src_ol
	if has_infect:
		engine.modify_player_counter(target_pid, "poison", amount)
	else:
		engine.modify_life(target_pid, -amount)
		var tox_rx := MagicRules.rx("toxic\\s+(\\d+)")
		var tm := tox_rx.search(src_ol)
		if tm:
			engine.modify_player_counter(target_pid, "poison", tm.get_string(1).to_int())
	var kw_nums: Dictionary = source.parsed_abilities.get("kw_numbers", {}) if "parsed_abilities" in source else {}
	var pois_n: int = int(kw_nums.get("poisonous", 0))
	if pois_n > 0:
		engine.modify_player_counter(target_pid, "poison", pois_n)
	var ren_n: int = int(kw_nums.get("renown", 0))
	if ren_n > 0 and not (source.has_meta("is_renowned") and bool(source.get_meta("is_renowned"))):
		source.set_meta("is_renowned", true)
		if source.has_method("modify_counters"): source.modify_counters(ren_n)
	if source.has_method("has_keyword") and bool(source.has_keyword("ingest")):
		var t_lib: Array = engine.library_stack if target_pid == engine.local_player_id else engine.player_libraries.get(target_pid, [])
		if not t_lib.is_empty():
			var top_c: Node3D = t_lib.pop_back()
			if is_instance_valid(top_c): engine.zone_manager.move_to_exile(top_c)
	dmg_totals[target_pid] = int(dmg_totals.get(target_pid, 0)) + amount
	if _get_eb(): _get_eb().damage_dealt.emit(source, target_pid, amount)
	var atk_owner: int = engine.get_card_owner_id(source)
	if engine.monarch_player_id == target_pid:
		engine.set_monarch(atk_owner)
	if source.has_method("has_custom_status") and bool(source.has_custom_status("Ring-bearer")):
		var rb_lvl: int = int(engine.player_counters.get(atk_owner, {}).get("ring", 0))
		if rb_lvl >= 4:
			for opp_r in [1, 2, 3, 4]:
				if opp_r != atk_owner and not engine.is_player_eliminated(opp_r):
					engine.modify_life(opp_r, -3)
	if engine.initiative_player_id == target_pid:
		engine.set_initiative(atk_owner)
	var is_cmd: bool = (source.has_meta("is_commander") and bool(source.get_meta("is_commander"))) or (source in engine.command_zone_cards)
	if is_cmd:
		if not engine.commander_damage.has(target_pid):
			engine.commander_damage[target_pid] = {}
		engine.commander_damage[target_pid][source] = int(engine.commander_damage[target_pid].get(source, 0)) + amount
	if source.has_method("has_keyword") and bool(source.has_keyword("lifelink")):
		var ll_pid: int = engine.get_card_owner_id(source)
		engine.modify_life(ll_pid, amount)
		gain_totals[ll_pid] = int(gain_totals.get(ll_pid, 0)) + amount

func _cleanup_combat_declarations() -> void:
	for c_mb in engine.battlefield_non_lands + engine.battlefield_lands:
		if is_instance_valid(c_mb) and c_mb.has_meta("must_block_attacker"):
			c_mb.remove_meta("must_block_attacker")
	selected_blocker = null
	blocker_damage_order.clear()
	for m_tok in (engine.battlefield_non_lands + engine.battlefield_lands).duplicate():
		if is_instance_valid(m_tok) and m_tok.has_meta("exile_at_end_of_combat") and bool(m_tok.get_meta("exile_at_end_of_combat")):
			m_tok.remove_meta("exile_at_end_of_combat")
			engine.zone_manager.move_to_exile(m_tok)
		elif is_instance_valid(m_tok) and m_tok.has_meta("sacrifice_at_eoc") and bool(m_tok.get_meta("sacrifice_at_eoc")):
			m_tok.remove_meta("sacrifice_at_eoc")
			engine.zone_manager.move_to_graveyard(m_tok)
	for card in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(card): continue
		card.set("is_attacking", false)
		if card.has_meta("attacking_target_planeswalker"): card.remove_meta("attacking_target_planeswalker")
		card.set("is_blocking", false)
		card.set("blocking_target_creature", null)

		if card.has_method("set_combat_status"):
			card.set_combat_status("")
		card.refresh_visual_status()
	engine.zone_manager.update_battlefield_positions(true)

static func _compute_combat_outcome(attacker: Node3D, blocker: Node3D) -> Dictionary:
	var atk_pow: int = int(attacker.get("dynamic_power")) if attacker.get("dynamic_power") != null else 0
	var atk_tou: int = int(attacker.get("dynamic_toughness")) if attacker.get("dynamic_toughness") != null else 0
	var blk_pow: int = int(blocker.get("dynamic_power")) if blocker.get("dynamic_power") != null else 0
	var blk_tou: int = int(blocker.get("dynamic_toughness")) if blocker.get("dynamic_toughness") != null else 0

	var atk_fs: bool = attacker.has_method("has_keyword") and (bool(attacker.has_keyword("first strike")) or bool(attacker.has_keyword("double strike")))
	var blk_fs: bool = blocker.has_method("has_keyword") and (bool(blocker.has_keyword("first strike")) or bool(blocker.has_keyword("double strike")))
	var atk_dt: bool = attacker.has_method("has_keyword") and bool(attacker.has_keyword("deathtouch"))
	var blk_dt: bool = blocker.has_method("has_keyword") and bool(blocker.has_keyword("deathtouch"))
	var atk_ind: bool = attacker.has_method("has_keyword") and bool(attacker.has_keyword("indestructible"))
	var blk_ind: bool = blocker.has_method("has_keyword") and bool(blocker.has_keyword("indestructible"))

	var blk_dies: bool = (not blk_ind) and (atk_pow >= blk_tou or (atk_dt and atk_pow > 0))
	var atk_dies: bool = (not atk_ind) and (blk_pow >= atk_tou or (blk_dt and blk_pow > 0))

	if atk_fs and not blk_fs and blk_dies:
		# Blocker dies in First Strike step before dealing normal damage
		if not (attacker.has_method("has_keyword") and bool(attacker.has_keyword("double strike"))):
			atk_dies = false
		else:
			atk_dies = false
	elif blk_fs and not atk_fs and atk_dies:
		# Attacker dies in First Strike step before dealing normal damage
		blk_dies = false

	return {
		"atk_pow": atk_pow, "atk_tou": atk_tou,
		"blk_pow": blk_pow, "blk_tou": blk_tou,
		"atk_dies": atk_dies, "blk_dies": blk_dies
	}

static func get_combat_badge_tag(attacker: Node3D, blocker: Node3D) -> String:
	var res := _compute_combat_outcome(attacker, blocker)
	var blk_dies := bool(res["blk_dies"])
	var atk_dies := bool(res["atk_dies"])
	if blk_dies and atk_dies: return "BLK (Trade)"
	if blk_dies: return "BLK (Dies)"
	if atk_dies: return "BLK (Wins)"
	return "BLK (Survives)"

static func get_combat_math_preview(attacker: Node3D, blocker: Node3D) -> String:
	var res := _compute_combat_outcome(attacker, blocker)
	var blk_dies := bool(res["blk_dies"])
	var atk_dies := bool(res["atk_dies"])
	var outcome := "Both Survive"
	if blk_dies and atk_dies: outcome = "Trade (Both Die)"
	elif blk_dies: outcome = "Blocker Dies"
	elif atk_dies: outcome = "Attacker Dies (Blocker Survives)"
	return "%d/%d vs %d/%d — %s" % [int(res["atk_pow"]), int(res["atk_tou"]), int(res["blk_pow"]), int(res["blk_tou"]), outcome]

func cycle_next_attacker() -> void:
	var active_pid: int = engine.turn_manager.active_player_id
	var eligible: Array[Node3D] = []
	for c in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(c) or not c.is_on_battlefield: continue
		if engine.get_card_owner_id(c) != active_pid: continue
		if not MagicRules.is_creature(c.card_data, 0, c): continue
		var is_atk: bool = bool(c.get("is_attacking"))
		var has_haste: bool = c.has_method("has_keyword") and bool(c.has_keyword("haste"))
		if is_atk or (not c.is_tapped and (not c.has_summoning_sickness or has_haste)):
			eligible.append(c)
	if eligible.is_empty(): return
	var idx: int = eligible.find(engine.hovered_card)
	var next_card: Node3D = eligible[(idx + 1) % eligible.size()]
	var cam := engine.get_node_or_null("Camera3D") as Camera3D
	if cam:
		var sp: Vector2 = cam.unproject_position(next_card.global_position)
		engine.get_viewport().warp_mouse(sp.clamp(Vector2.ZERO, engine.get_viewport().get_visible_rect().size))
	engine._on_card_hovered(next_card)

func prompt_damage_order_if_needed() -> void:
	if engine.turn_manager.active_player_id != engine.local_player_id: return
	var blockers_by_atk := {}
	for card in engine.battlefield_non_lands + engine.battlefield_lands:
		if is_instance_valid(card) and bool(card.get("is_blocking")) and card.get("blocking_target_creature") != null:
			var atk: Node3D = card.get("blocking_target_creature")
			if is_instance_valid(atk):
				if not blockers_by_atk.has(atk): blockers_by_atk[atk] = []
				blockers_by_atk[atk].append(card)
	for atk in blockers_by_atk.keys():
		var blks: Array = blockers_by_atk[atk]
		if blks.size() >= 2 and engine.hud_manager.has_method("open_damage_order_popup"):
			engine.hud_manager.open_damage_order_popup(atk, blks, func(ordered: Array):
				blocker_damage_order[atk] = ordered
			)
			break

func assign_attacker_target(attacker: Node3D, target_val: Variant) -> bool:
	if not is_instance_valid(attacker) or not bool(attacker.get("is_attacking")):
		return false
	if target_val is int:
		var pid := int(target_val)
		if pid == engine.get_card_owner_id(attacker) or engine.is_player_eliminated(pid): return false
		var tax_redir := _get_attack_tax_for_defender(pid)
		if tax_redir > 0 and not engine.can_pay_and_drain_cost("{%d}" % tax_redir, engine.get_card_owner_id(attacker)):
			if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
				engine.hud_manager.show_toast("Cannot attack P%d — requires paying {%d} tax" % [pid, tax_redir])
			return false
		attacker.set("attacking_target_player_id", pid)
		if attacker.has_meta("attacking_target_planeswalker"): attacker.remove_meta("attacking_target_planeswalker")
		if attacker.has_meta("attack_target_perm"): attacker.remove_meta("attack_target_perm")
		if attacker.has_method("set_combat_status"):
			attacker.set_combat_status("ATK -> %s" % engine.get_player_display_name(pid))
		if pid == engine.local_player_id and engine.turn_manager and engine.turn_manager.has_method("break_yield_on_threat"):
			engine.turn_manager.break_yield_on_threat("You are being attacked!")
		if _get_eb(): _get_eb().combat_declared.emit(attacker, pid)
		pending_attacker = null
		return true
	elif target_val is Node3D and is_instance_valid(target_val):
		var t_perm := target_val as Node3D
		var def_pid: int = engine.get_card_controller_id(t_perm)
		if MagicRules.is_battle(t_perm.card_data):
			if t_perm.has_meta("battle_protector_id"):
				def_pid = int(t_perm.get_meta("battle_protector_id"))
		if def_pid == engine.get_card_owner_id(attacker) or engine.is_player_eliminated(def_pid): return false
		attacker.set("attacking_target_player_id", def_pid)
		attacker.set_meta("attacking_target_planeswalker", t_perm)
		attacker.set_meta("attack_target_perm", t_perm)
		if attacker.has_method("set_combat_status"):
			attacker.set_combat_status("ATK -> %s" % str(t_perm.card_data.get("name", "Target")).left(12))
		if def_pid == engine.local_player_id and engine.turn_manager and engine.turn_manager.has_method("break_yield_on_threat"):
			engine.turn_manager.break_yield_on_threat("Your permanent is being attacked!")
		if _get_eb(): _get_eb().combat_declared.emit(attacker, def_pid)
		pending_attacker = null
		return true
	return false


func _apply_declare_attackers_triggers() -> void:
	var active_pid: int = engine.turn_manager.active_player_id
	var attackers: Array[Node3D] = []
	for c in engine.battlefield_non_lands + engine.battlefield_lands:
		if is_instance_valid(c) and bool(c.get("is_attacking")) and engine.get_card_owner_id(c) == active_pid:
			attackers.append(c)
	if attackers.is_empty(): return
	if attackers.size() == 1:
		var exalted_cnt := 0
		for p in engine.battlefield_non_lands + engine.battlefield_lands:
			if not is_instance_valid(p) or engine.get_card_owner_id(p) != active_pid: continue
			var p_ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
			if (p.has_method("has_keyword") and bool(p.has_keyword("exalted"))) or "exalted" in p_ol:
				exalted_cnt += 1
		if exalted_cnt > 0 and engine.has_method("_finalize_push_ability_to_stack"):
			engine._finalize_push_ability_to_stack(attackers[0], {
				"effect_raw": "target creature gets +%d/+%d until end of turn" % [exalted_cnt, exalted_cnt],
				"target_requirement": "creature"
			}, "Triggered (Exalted)", attackers[0])
	var ann_rx := MagicRules.rx("annihilator\\s+(\\d+)")
	var attacked_pids: Array[int] = []
	for a_p in attackers:
		var dp: int = int(a_p.get("attacking_target_player_id"))
		if dp > 0 and not (dp in attacked_pids): attacked_pids.append(dp)
	var max_opp_life := -999999
	for pid_l in [1, 2, 3, 4]:
		if not engine.is_player_eliminated(pid_l):
			max_opp_life = maxi(max_opp_life, int(engine.player_life.get(pid_l, 0)))
	if engine and engine.has_method("begin_trigger_batch"):
		engine.begin_trigger_batch()
	for atk in attackers:
		if not is_instance_valid(atk): continue
		atk.set_meta("attacked_this_turn", true)
		var fb_n: int = int(atk.parsed_abilities.get("kw_numbers", {}).get("firebending", 0)) if "parsed_abilities" in atk else 0
		if fb_n > 0 and active_pid == engine.local_player_id:
			engine.mana_pool["R"] = int(engine.mana_pool.get("R", 0)) + fb_n
			if _get_eb(): _get_eb().notify_mana(engine.mana_pool)
		if atk.has_method("has_custom_status") and bool(atk.has_custom_status("Ring-bearer")):
			var rb_a_lvl: int = int(engine.player_counters.get(active_pid, {}).get("ring", 0))
			if rb_a_lvl >= 2:
				AbilityResolver.execute_effect_text("draw a card, then discard a card", atk, null, engine, active_pid)
		if engine.has_method("check_and_queue_triggers"):
			engine.check_and_queue_triggers("ATTACK", atk)
		var a_ol := str(MagicRules.get_card_attribute(atk.card_data, "oracle_text", "")).to_lower()
		var am := ann_rx.search(a_ol)
		if am:
			var ann_n := am.get_string(1).to_int()
			var def_pid: int = int(atk.get("attacking_target_player_id"))
			if ann_n > 0 and def_pid > 0:
				AbilityResolver.execute_effect_text("target player sacrifices %d permanents" % ann_n, atk, def_pid, engine, active_pid)
		if atk.has_method("has_keyword") and bool(atk.has_keyword("battle cry")):
			for other_a in attackers:
				if other_a != atk and is_instance_valid(other_a):
					other_a.temp_power_modifier += 1
					other_a.refresh_visual_status()
		if atk.has_method("has_keyword") and bool(atk.has_keyword("melee")):
			var m_bonus := maxi(1, attacked_pids.size())
			atk.temp_power_modifier += m_bonus; atk.temp_toughness_modifier += m_bonus; atk.refresh_visual_status()
		if atk.has_method("has_keyword") and bool(atk.has_keyword("dethrone")):
			var d_pid: int = int(atk.get("attacking_target_player_id"))
			if d_pid > 0 and int(engine.player_life.get(d_pid, 0)) >= max_opp_life and atk.has_method("modify_counters"):
				atk.modify_counters(1)
		if atk.has_method("has_keyword") and bool(atk.has_keyword("training")):
			for other_a in attackers:
				if other_a != atk and is_instance_valid(other_a) and int(other_a.dynamic_power) > int(atk.dynamic_power):
					if atk.has_method("modify_counters"): atk.modify_counters(1)
					break
		if atk.has_method("has_keyword") and bool(atk.has_keyword("mentor")):
			for other_a in attackers:
				if other_a != atk and is_instance_valid(other_a) and int(other_a.dynamic_power) < int(atk.dynamic_power):
					if other_a.has_method("modify_counters"): other_a.modify_counters(1)
					break
		if atk.has_method("has_keyword") and bool(atk.has_keyword("enlist")):
			var enl_cands: Array[Node3D] = []
			for ec in engine.battlefield_non_lands:
				if not is_instance_valid(ec) or ec == atk or not ec.is_on_battlefield or engine.get_card_controller_id(ec) != active_pid: continue
				if not MagicRules.is_creature(ec.card_data, 0, ec) or ec.is_tapped or bool(ec.get("is_attacking")): continue
				var ec_haste: bool = ec.has_method("has_keyword") and bool(ec.has_keyword("haste"))
				if ec.has_summoning_sickness and not ec_haste: continue
				enl_cands.append(ec)
			if not enl_cands.is_empty():
				var atk_e_ref := atk
				var do_enlist := func(enl_c: Node3D):
					if is_instance_valid(enl_c) and is_instance_valid(atk_e_ref) and not enl_c.is_tapped:
						enl_c.toggle_tap()
						atk_e_ref.temp_power_modifier += maxi(0, int(enl_c.dynamic_power))
						atk_e_ref.refresh_visual_status()
						engine.zone_manager.update_battlefield_positions(true)
				if active_pid == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
					var eo: Array[String] = []
					for ec2 in enl_cands: eo.append("Enlist %s (+%d/+0)" % [str(ec2.card_data.get("name", "Creature")), maxi(0, int(ec2.dynamic_power))])
					eo.append("Decline")
					engine.hud_manager.open_choice_popup("ENLIST — %s" % str(atk.card_data.get("name", "Attacker")).to_upper(), eo, func(ei: int):
						if ei >= 0 and ei < enl_cands.size(): do_enlist.call(enl_cands[ei])
					)
				else:
					do_enlist.call(enl_cands[0])
		if atk.has_method("has_keyword") and bool(atk.has_keyword("decayed")):
			atk.set_meta("sacrifice_at_eoc", true)
		if atk.has_method("has_keyword") and bool(atk.has_keyword("provoke")):
			var prov_def_pid: int = int(atk.get("attacking_target_player_id"))
			var prov_cands: Array[Node3D] = []
			for dc in engine.battlefield_non_lands + engine.battlefield_lands:
				if is_instance_valid(dc) and dc.is_on_battlefield and engine.get_card_controller_id(dc) == prov_def_pid and MagicRules.is_creature(dc.card_data, 0, dc):
					prov_cands.append(dc)
			if not prov_cands.is_empty():
				var atk_prov_ref := atk
				var apply_provoke := func(tgt_v: Variant):
					if not (tgt_v is Node3D) or not is_instance_valid(tgt_v) or not is_instance_valid(atk_prov_ref): return
					var pt := tgt_v as Node3D
					if pt.is_tapped: pt.toggle_tap()
					pt.set_meta("must_block_attacker", atk_prov_ref)
				if active_pid == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("start_generic_targeting"):
					engine.hud_manager.start_generic_targeting("PROVOKE — TARGET CREATURE TO BLOCK", apply_provoke, "creature", atk_prov_ref, "untap and block")
				else:
					apply_provoke.call(prov_cands[0])
		var mob_n: int = int(atk.parsed_abilities.get("kw_numbers", {}).get("mobilize", 0)) if "parsed_abilities" in atk else 0
		if mob_n > 0 and engine.has_method("_spawn_single_token_instance"):
			var def_pid_mob: int = int(atk.get("attacking_target_player_id"))
			for _mi in range(mob_n):
				var m_tok: Node3D = engine._spawn_single_token_instance({"name": "Warrior", "type_line": "Token Creature — Warrior", "power": "1", "toughness": "1", "colors": ["R"], "oracle_text": ""}, active_pid)
				if is_instance_valid(m_tok):
					m_tok.set_meta("sacrifice_at_eoc", true); m_tok.set("has_summoning_sickness", false)
					m_tok.set("is_tapped", true); m_tok.rotation_degrees.y = -90.0
					m_tok.set("is_attacking", true); m_tok.set("attacking_target_player_id", def_pid_mob)
					if m_tok.has_method("set_combat_status"): m_tok.set_combat_status("ATK -> %s" % engine.get_player_display_name(def_pid_mob))
					if m_tok.has_method("refresh_visual_status"): m_tok.refresh_visual_status()
			if engine.zone_manager: engine.zone_manager.update_battlefield_positions(true)
		var has_myriad: bool = (atk.has_method("has_keyword") and bool(atk.has_keyword("myriad"))) or ("myriad" in a_ol)
		if has_myriad and engine.has_method("_spawn_single_token_instance"):
			var def_pid_m: int = int(atk.get("attacking_target_player_id"))
			var spawned_any_myriad := false
			for opp_pid in [1, 2, 3, 4]:
				if opp_pid == active_pid or opp_pid == def_pid_m: continue
				if engine.has_method("is_player_eliminated") and engine.is_player_eliminated(opp_pid): continue
				var copy_data: Dictionary = atk.card_data.duplicate(true)
				var tok: Node3D = engine._spawn_single_token_instance(copy_data, active_pid)
				if is_instance_valid(tok):
					spawned_any_myriad = true
					tok.set_meta("exile_at_end_of_combat", true)
					tok.set("has_summoning_sickness", false)
					tok.set("is_tapped", true)
					tok.rotation_degrees.y = -90.0
					tok.set("is_attacking", true)
					tok.set("attacking_target_player_id", opp_pid)
					if tok.has_method("set_combat_status"): tok.set_combat_status("ATK -> %s" % engine.get_player_display_name(opp_pid))
					if tok.has_method("refresh_visual_status"): tok.refresh_visual_status()
			if spawned_any_myriad and engine.zone_manager:
				engine.zone_manager.update_battlefield_positions(true)
	if engine and engine.has_method("flush_trigger_batch"):
		engine.flush_trigger_batch()


func _get_attack_tax_for_defender(def_pid: int) -> int:
	var tax := 0
	var rx := MagicRules.rx("can't attack you unless.*pays?\\s+\\{(\\d+)\\}")
	for p in engine.battlefield_lands + engine.battlefield_non_lands:
		if not is_instance_valid(p) or engine.get_card_controller_id(p) != def_pid: continue
		var ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		var m := rx.search(ol)
		if m: tax += m.get_string(1).to_int()
	return tax

static func can_creature_block(atk: Node3D, blk: Node3D) -> bool:
	if not is_instance_valid(atk) or not is_instance_valid(blk):
		return false
	if is_creature_cant_block(blk):
		return false
	var atk_ol := str(MagicRules.get_card_attribute(atk.card_data, "oracle_text", "")).to_lower()
	if "can't be blocked" in atk_ol:
		if not ("can't be blocked except" in atk_ol) and not ("can't be blocked by" in atk_ol):
			return false
		var p_rx := MagicRules.rx("can't be blocked by creatures with power (\\d+) or (greater|less)")
		var pm := p_rx.search(atk_ol)
		if pm:
			var p_lim := pm.get_string(1).to_int()
			var cmp_dir := pm.get_string(2)
			if cmp_dir == "greater" and int(blk.dynamic_power) >= p_lim: return false
			if cmp_dir == "less" and int(blk.dynamic_power) <= p_lim: return false
	if atk.has_meta("space_sector") or blk.has_meta("space_sector"):
		var s_a: String = str(atk.get_meta("space_sector")) if atk.has_meta("space_sector") else ""
		var s_b: String = str(blk.get_meta("space_sector")) if blk.has_meta("space_sector") else ""
		if s_a != s_b:
			return false
	if atk.has_method("has_keyword") and bool(atk.has_keyword("shadow")):
		if not (blk.has_method("has_keyword") and bool(blk.has_keyword("shadow"))):
			return false
	if atk.has_method("has_keyword") and bool(atk.has_keyword("horsemanship")):
		if not (blk.has_method("has_keyword") and bool(blk.has_keyword("horsemanship"))):
			return false
	var atk_flying: bool = atk.has_method("has_keyword") and bool(atk.has_keyword("flying"))
	var blk_can_reach: bool = blk.has_method("has_keyword") and (bool(blk.has_keyword("flying")) or bool(blk.has_keyword("reach")))
	if atk_flying and not blk_can_reach:
		return false
	if MagicRules.has_protection_from(atk, blk):
		return false
	var blk_tl := MagicRules.get_card_type_line(blk.card_data).to_lower()
	var blk_cols: Array = blk.card_data.get("colors", [])
	if atk.has_method("has_keyword") and bool(atk.has_keyword("fear")):
		if not ("artifact" in blk_tl) and not ("B" in blk_cols):
			return false
	if atk.has_method("has_keyword") and bool(atk.has_keyword("intimidate")):
		var shares_col := false
		for ac in atk.card_data.get("colors", []):
			if ac in blk_cols: shares_col = true; break
		if not ("artifact" in blk_tl) and not shares_col:
			return false
	if blk.has_method("has_keyword") and bool(blk.has_keyword("decayed")):
		return false
	if blk.has_method("has_custom_status") and bool(blk.has_custom_status("Suspected")):
		return false
	if blk.has_method("has_keyword") and bool(blk.has_keyword("unleash")) and int(blk.get("counter_amount")) > 0:
		return false
	var eng: Node = blk.get_parent()
	while eng != null and not ("battlefield_lands" in eng):
		eng = eng.get_parent()
	if atk.has_method("has_keyword") and eng != null and "battlefield_lands" in eng:
		var blk_owner: int = eng.get_card_controller_id(blk)
		for lw in [["plainswalk", "plains"], ["islandwalk", "island"], ["swampwalk", "swamp"], ["mountainwalk", "mountain"], ["forestwalk", "forest"], ["nonbasic landwalk", "nonbasic"], ["artifact landwalk", "artifact"], ["legendary landwalk", "legendary"]]:
			if bool(atk.has_keyword(lw[0])):
				for perm in eng.battlefield_lands:
					if is_instance_valid(perm) and eng.get_card_controller_id(perm) == blk_owner:
						var p_tl := MagicRules.get_card_type_line(perm.card_data).to_lower()
						if lw[1] == "nonbasic" and not ("basic" in p_tl): return false
						elif lw[1] in p_tl: return false
	var atk_is_rb: bool = atk.has_method("has_custom_status") and bool(atk.has_custom_status("Ring-bearer"))
	if atk_is_rb or (atk.has_method("has_keyword") and bool(atk.has_keyword("skulk"))):
		if int(blk.dynamic_power) > int(atk.dynamic_power):
			return false
	return true

func _get_combat_damage_stat(creat: Node3D) -> int:
	if creat == null or not is_instance_valid(creat): return 0
	var c_ctrl: int = engine.get_card_controller_id(creat)
	var use_tou := false
	for p in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		var ol := OracleParser.get_active_oracle_text_for_permanent(p).to_lower()
		if "assigns combat damage equal to its toughness" in ol or "assign combat damage equal to their toughness" in ol:
			if "you control" in ol and engine.get_card_controller_id(p) != c_ctrl: continue
			if "defender" in ol and not (creat.has_method("has_keyword") and bool(creat.has_keyword("defender"))): continue
			use_tou = true
			break
	return int(creat.dynamic_toughness) if use_tou else int(creat.dynamic_power)
