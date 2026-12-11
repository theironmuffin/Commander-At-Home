class_name ZoneManager
extends Node

func _get_eb() -> Node:
	return get_node_or_null("/root/EventBus")


var engine: Node = null

func setup(main_engine: Node) -> void:
	engine = main_engine

func update_zone_counters() -> void:
	if engine.library_count_label: MagicRules.sync_label3d_shadow(engine.library_count_label, str(engine.library_stack.size()))
	if engine.graveyard_count_label: MagicRules.sync_label3d_shadow(engine.graveyard_count_label, str(engine.graveyard_stack.size()))
	if engine.exile_count_label: MagicRules.sync_label3d_shadow(engine.exile_count_label, str(engine.exile_stack.size()))
	for pid in engine.player_zone_labels.keys():
		if pid == engine.local_player_id: continue
		var lbls: Dictionary = engine.player_zone_labels[pid]
		if lbls.get("library"): MagicRules.sync_label3d_shadow(lbls["library"], str(engine.player_libraries.get(pid, []).size()))
		if lbls.get("graveyard"): MagicRules.sync_label3d_shadow(lbls["graveyard"], str(engine.player_graveyards.get(pid, []).size()))
		if lbls.get("exile"): MagicRules.sync_label3d_shadow(lbls["exile"], str(engine.player_exile.get(pid, []).size()))

func _compute_player_tax_text(pid: int) -> String:
	var tracked: Array = []
	if "player_commander_cards" in engine and engine.player_commander_cards.has(pid):
		for c in engine.player_commander_cards[pid]:
			if is_instance_valid(c) and not (c.has_meta("is_companion") and bool(c.get_meta("is_companion"))):
				tracked.append(c)
	if tracked.is_empty():
		var cmd_list: Array = engine.command_zone_cards if pid == engine.local_player_id else engine.player_command_zones.get(pid, [])
		for c in cmd_list:
			if is_instance_valid(c) and not (c.has_meta("is_companion") and bool(c.get_meta("is_companion"))):
				tracked.append(c)
	var parts: Array[String] = []
	for c in tracked:
		parts.append(str(int(engine.commander_cast_counts.get(c, 0)) * 2))
	return " / ".join(parts) if not parts.is_empty() else "0"


func _sync_zone_badge_width(lbl: Label3D, txt: String) -> void:
	if not is_instance_valid(lbl): return
	var bd := lbl.get_node_or_null("FlatZoneBadge") as MeshInstance3D
	if bd and bd.mesh is QuadMesh:
		(bd.mesh as QuadMesh).size = Vector2(maxf(0.28, 0.14 + float(txt.length()) * 0.085), 0.16)


func update_commander_tax_counter() -> void:
	if engine.commander_count_label:
		var txt := _compute_player_tax_text(engine.local_player_id)
		MagicRules.sync_label3d_shadow(engine.commander_count_label, txt)
		_sync_zone_badge_width(engine.commander_count_label, txt)
	for pid in engine.player_zone_labels.keys():
		if pid == engine.local_player_id: continue
		var lbl: Label3D = engine.player_zone_labels[pid].get("command")
		if lbl:
			var p_txt := _compute_player_tax_text(int(pid))
			MagicRules.sync_label3d_shadow(lbl, p_txt)
			_sync_zone_badge_width(lbl, p_txt)

func untap_single_card(card_node: Node3D) -> void:
	if card_node:
		if card_node.has_method("get_named_counter") and card_node.get_named_counter("stun") > 0:
			card_node.modify_named_counter("stun", -1)
			return
		card_node.is_tapped = false
		engine.event_ledger.log_event(GameEventLedger.EventType.CARD_UNTAPPED, {"card_name": card_node.card_data.get("name", "")})
		update_battlefield_positions(true)

static func is_untap_prevented(card: Node3D, is_ctrl_untap_step: bool = true) -> bool:
	if not is_instance_valid(card): return false
	if not ("abilities_removed" in card and bool(card.abilities_removed)):
		var ol := OracleParser.get_active_oracle_text_for_permanent(card).to_lower()
		if "doesn't untap during" in ol or "does not untap during" in ol:
			if "your untap step" in ol or "its controller's untap step" in ol:
				if is_ctrl_untap_step: return true
			else:
				return true
	var atts: Variant = card.get("attachments")
	if atts is Array:
		for att in atts:
			if not is_instance_valid(att): continue
			if att.has_meta("phased_out") and bool(att.get_meta("phased_out")): continue
			if "abilities_removed" in att and bool(att.abilities_removed): continue
			var att_ol := OracleParser.get_active_oracle_text_for_permanent(att).to_lower()
			if "doesn't untap during" in att_ol or "does not untap during" in att_ol:
				if "its controller's untap step" in att_ol or "your untap step" in att_ol:
					if is_ctrl_untap_step: return true
				else:
					return true
	return false

func _has_live_bound_control_target(card: Node3D) -> bool:
	if not is_instance_valid(card) or not card.has_meta("bound_control_targets"): return false
	var arr: Variant = card.get_meta("bound_control_targets")
	if not (arr is Array): return false
	for t in arr:
		if is_instance_valid(t) and bool(t.is_on_battlefield):
			return true
	return false

func untap_all(target_player_id: int = 1) -> void:
	var is_ctrl_untap_step: bool = (engine.turn_manager != null and int(engine.turn_manager.active_player_id) == target_player_id)
	var untapped_cards: Array[Node3D] = []
	for card in engine.battlefield_lands + engine.battlefield_non_lands:
		if is_instance_valid(card) and not (card.has_meta("phased_out") and bool(card.get_meta("phased_out"))) and engine.get_card_controller_id(card) == target_player_id:
			card.has_summoning_sickness = false
			var was_tapped: bool = bool(card.is_tapped)
			if card.is_tapped and card.has_meta("exerted_skip_untap") and bool(card.get_meta("exerted_skip_untap")):
				card.remove_meta("exerted_skip_untap")
			elif card.is_tapped and card.has_meta("skip_next_untap") and bool(card.get_meta("skip_next_untap")):
				card.remove_meta("skip_next_untap")
			elif card.is_tapped and card.has_method("get_named_counter") and card.get_named_counter("stun") > 0:
				card.modify_named_counter("stun", -1)
			elif card.is_tapped and is_untap_prevented(card, is_ctrl_untap_step):
				pass
			elif card.is_tapped and is_ctrl_untap_step and not ("abilities_removed" in card and bool(card.abilities_removed)) and ("may choose not to untap" in OracleParser.get_active_oracle_text_for_permanent(card).to_lower()):
				var is_soak := engine.has_meta("is_soak_test") and bool(engine.get_meta("is_soak_test"))
				if target_player_id == engine.local_player_id and not is_soak and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
					var c_ref: Node3D = card
					var eng_ref: Node = engine
					engine.hud_manager.open_choice_popup("UNTAP — %s" % str(card.card_data.get("name", "Permanent")), ["Keep Tapped (Do Not Untap)", "Untap"], func(idx: int):
						if idx == 1 and is_instance_valid(c_ref) and c_ref.is_tapped:
							c_ref.is_tapped = false
							if eng_ref.has_method("check_and_queue_triggers"):
								eng_ref.check_and_queue_triggers("BECOMES_UNTAPPED", c_ref)
							if eng_ref.zone_manager: eng_ref.zone_manager.update_battlefield_positions(true)
							if eng_ref.has_method("run_state_based_actions"): eng_ref.run_state_based_actions()
					)
				elif not _has_live_bound_control_target(card):
					card.is_tapped = false
			else:
				card.is_tapped = false
			if was_tapped and not card.is_tapped:
				untapped_cards.append(card)
	for uc in untapped_cards:
		if is_instance_valid(uc) and engine.has_method("check_and_queue_triggers"):
			engine.check_and_queue_triggers("BECOMES_UNTAPPED", uc)

	engine.event_ledger.log_event(GameEventLedger.EventType.CARD_UNTAPPED, {"target_player_id": target_player_id})
	update_battlefield_positions(true)

func shuffle_library() -> void:
	if engine.library_stack.is_empty(): return
	if _get_eb(): _get_eb().play_sfx("shuffle")
	for c in engine.library_stack:
		if c.has_method("setup_library"): c.setup_library()

	engine.library_stack.shuffle()
	var tween := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for i in range(engine.library_stack.size()):
		var c: Node3D = engine.library_stack[i]
		var lj := _get_card_jitter(c)
		tween.tween_property(c, "position", Vector3(float(lj["dx"]) * 0.6, i * engine.card_thickness, float(lj["dz"]) * 0.6), 0.35)
		tween.tween_property(c, "quaternion", Quaternion(Vector3.UP, float(lj["dyaw"]) * 0.9), 0.35)

func draw_card() -> void:
	if engine.library_stack.is_empty():
		if not engine.mulligan_phase_active and engine.turn_manager != null and engine.turn_manager.turn_number >= 1:
			if _check_empty_library_win_replacement(engine.local_player_id): return
			engine.drawn_from_empty_library[engine.local_player_id] = true
			engine.run_state_based_actions()
		return
	if _get_eb(): _get_eb().play_sfx("draw")
	var card_node: Node3D = engine.library_stack.pop_back()
	var global_trans := card_node.global_transform
	card_node.reparent(engine.hand_container, true)
	card_node.global_transform = global_trans

	if card_node.has_method("make_active"): card_node.make_active(card_node.card_data)
	engine.connect_card_signals(card_node)
	card_node.set_meta("arc_draw_anim", true)
	engine.hand_cards.append(card_node)
	if engine.has_method("record_match_stat"): engine.record_match_stat(engine.local_player_id, "cards_drawn", 1)

	engine.event_ledger.log_event(GameEventLedger.EventType.CARD_MOVED, {
		"card_name": card_node.card_data.get("name", ""),
		"from_zone": "Library",
		"to_zone": "Hand",
		"player_id": engine.local_player_id
	})

	update_hand_positions(true)
	update_zone_counters()
	if not engine.mulligan_phase_active and engine.turn_manager != null and engine.turn_manager.turn_number >= 1:
		if "draws_this_turn_by_player" in engine:
			engine.draws_this_turn_by_player[engine.local_player_id] = int(engine.draws_this_turn_by_player.get(engine.local_player_id, 0)) + 1
		if "draw_step_draws_this_turn_by_player" in engine and engine.turn_manager.current_turn_phase == TurnManager.TurnPhase.DRAW_STEP and engine.turn_manager.active_player_id == engine.local_player_id:
			engine.draw_step_draws_this_turn_by_player[engine.local_player_id] = int(engine.draw_step_draws_this_turn_by_player.get(engine.local_player_id, 0)) + 1
		engine.check_and_queue_triggers("DRAW", null, engine.local_player_id)
		if "draws_this_turn_by_player" in engine and int(engine.draws_this_turn_by_player.get(engine.local_player_id, 0)) == 1 and "parsed_abilities" in card_node:
			var mir_cost: String = str(card_node.parsed_abilities.get("kw_costs", {}).get("miracle", ""))
			if not mir_cost.is_empty() and engine.can_player_potentially_afford(mir_cost, engine.local_player_id) and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
				var mir_ref := card_node
				engine.hud_manager.open_choice_popup("MIRACLE — %s (%s)?" % [str(card_node.card_data.get("name", "Card")).to_upper(), mir_cost], ["Cast for Miracle (%s)" % mir_cost, "Keep in Hand"], func(mi: int):
					if mi == 0 and is_instance_valid(mir_ref) and (mir_ref in engine.hand_cards) and engine.can_pay_and_drain_cost(mir_cost, engine.local_player_id, {"is_activated": false}):
						engine.cast_revealed_spell_immediately(mir_ref, engine.local_player_id, true)
				)

func draw_opponent_card(player_id: int) -> void:
	var opp_lib: Array = engine.player_libraries.get(player_id, [])
	var opp_hand: Array = engine.player_hands.get(player_id, [])
	var opp_hand_cont: Node3D = engine.player_hand_containers.get(player_id, null)

	if opp_lib.is_empty():
		if not engine.mulligan_phase_active and engine.turn_manager != null and engine.turn_manager.turn_number >= 1:
			if _check_empty_library_win_replacement(player_id): return
			engine.drawn_from_empty_library[player_id] = true
			engine.run_state_based_actions()
		return
	if _get_eb(): _get_eb().play_sfx("draw")

	var card_node: Node3D = opp_lib.pop_back()
	if is_instance_valid(card_node):
		if opp_hand_cont:
			var global_trans := card_node.global_transform
			card_node.reparent(opp_hand_cont, true)
			card_node.global_transform = global_trans

		card_node.set_meta("arc_draw_anim", true)
		opp_hand.append(card_node)
		if engine.has_method("record_match_stat"): engine.record_match_stat(player_id, "cards_drawn", 1)
		update_opponent_hand_positions(player_id, true)
		update_zone_counters()
		engine.event_ledger.log_event(GameEventLedger.EventType.CARD_MOVED, {
			"card_name": card_node.card_data.get("name", ""),
			"from_zone": "Library",
			"to_zone": "Hand",
			"player_id": player_id
		})
		if not engine.mulligan_phase_active and engine.turn_manager != null and engine.turn_manager.turn_number >= 1:
			if "draws_this_turn_by_player" in engine:
				engine.draws_this_turn_by_player[player_id] = int(engine.draws_this_turn_by_player.get(player_id, 0)) + 1
			if "draw_step_draws_this_turn_by_player" in engine and engine.turn_manager.current_turn_phase == TurnManager.TurnPhase.DRAW_STEP and engine.turn_manager.active_player_id == player_id:
				engine.draw_step_draws_this_turn_by_player[player_id] = int(engine.draw_step_draws_this_turn_by_player.get(player_id, 0)) + 1
			engine.check_and_queue_triggers("DRAW", null, player_id)


func update_opponent_hand_positions(pid: int, animated: bool = false) -> void:
	var opp_hand: Array = engine.player_hands.get(pid, [])
	var hand_size: int = opp_hand.size()
	if animated and hand_size == 0: return

	var total_width := minf(max(0, hand_size - 1) * engine.card_spacing_x, engine.max_hand_width)
	var current_spacing: float = total_width / float(max(1, hand_size - 1)) if hand_size > 1 else engine.card_spacing_x
	var start_x := -total_width / 2.0
	for i in range(hand_size):
		var card_instance: Node3D = opp_hand[i]
		if not is_instance_valid(card_instance): continue
		var target_pos := Vector3(start_x + (i * current_spacing), 0.0, float(i) * 0.002)
		var target_rot := Vector3(deg_to_rad(80.0), 0.0, PI)
		if animated:
			if card_instance.has_meta("arc_draw_anim"):
				card_instance.remove_meta("arc_draw_anim")
				_tween_bezier_arc(card_instance, target_pos, target_rot, 0.48, 0.36)
			else:
				_start_card_tween(card_instance, target_pos, target_rot, 0.35)
		else:
			_kill_card_tweens(card_instance)
			card_instance.position = target_pos
			card_instance.rotation = target_rot


func update_hand_positions(animated: bool = false) -> void:
	var hand_size: int = engine.hand_cards.size()
	for hc in engine.hand_cards:
		if is_instance_valid(hc) and hc.has_method("set_hand_light_layer"):
			hc.set_hand_light_layer(true)
	if animated and hand_size == 0: return

	var total_width := minf(max(0, hand_size - 1) * engine.card_spacing_x, engine.max_hand_width)
	var current_spacing: float = total_width / float(max(1, hand_size - 1)) if hand_size > 1 else engine.card_spacing_x
	var start_x := -total_width / 2.0

	for i in range(hand_size):
		var card_instance: Node3D = engine.hand_cards[i]
		if card_instance.has_meta("_dragging_in_hand") and bool(card_instance.get_meta("_dragging_in_hand")):
			continue
		var target_pos := Vector3(start_x + (i * current_spacing), 0.0, float(i) * 0.002)
		var target_rot := Vector3(deg_to_rad(80.0), 0.0, 0.0)

		if animated:
			_start_card_tween(card_instance, target_pos, target_rot, 0.35)
		else:
			_kill_card_tweens(card_instance)
			card_instance.position = target_pos
			card_instance.rotation = target_rot

func update_battlefield_positions(animated: bool = false) -> void:
	if animated and engine.battlefield_lands.is_empty() and engine.battlefield_non_lands.is_empty(): return

	# Arrange all 4 seats in their respective station anchors so every player sees every board in its true seat
	for pid in [1, 2, 3, 4]:
		if not engine.player_stations.has(pid): continue
		var st: Dictionary = engine.player_stations[pid]
		var lands_anc: Node3D = st["lands_anchor"]
		var support_anc: Node3D = st.get("support_anchor", st["non_lands_anchor"])
		var non_lands_anc: Node3D = st["non_lands_anchor"]
		var opp_lands: Array[Node3D] = []
		var opp_support_left: Array[Node3D] = []
		var opp_support_pws: Array[Node3D] = []
		var opp_creatures: Array[Node3D] = []
		for c in engine.battlefield_lands + engine.battlefield_non_lands:
			if not is_instance_valid(c) or engine.get_card_controller_id(c) != pid: continue
			if c.get("attached_to") != null: continue
			var f_zm: int = int(c.get("active_face_index")) if "active_face_index" in c else 0
			var is_creat_row := MagicRules.is_creature(c.card_data, f_zm, c)
			var dst_anc: Node3D = non_lands_anc if is_creat_row else (lands_anc if MagicRules.is_land(c.card_data) else support_anc)
			if c.get_parent() != dst_anc:
				var gt_c: Transform3D = c.global_transform
				c.reparent(dst_anc, true)
				c.global_transform = gt_c
			if is_creat_row:
				opp_creatures.append(c)
			elif MagicRules.is_land(c.card_data):
				opp_lands.append(c)
			elif MagicRules.is_planeswalker(c.card_data):
				opp_support_pws.append(c)
			else:
				opp_support_left.append(c)
		if not opp_lands.is_empty() and lands_anc:
			_arrange_cards_in_row(opp_lands, engine.battlefield_lands_spacing_x, 0.0, 0.0, animated, null, lands_anc)
		if (not opp_support_left.is_empty() or not opp_support_pws.is_empty()) and support_anc:
			_arrange_split_support_row(opp_support_left, opp_support_pws, engine.battlefield_non_lands_spacing_x, animated, support_anc)
		if not opp_creatures.is_empty() and non_lands_anc:
			_arrange_cards_in_row(opp_creatures, engine.battlefield_non_lands_spacing_x, 0.0, 0.0, animated, null, non_lands_anc)
	for perm in engine.battlefield_lands + engine.battlefield_non_lands:
		if is_instance_valid(perm):
			if perm.has_method("set_hand_light_layer"):
				perm.set_hand_light_layer(false)
			if perm.has_meta("linked_exiled_cards"):
				_update_linked_exile_for_host(perm)

func _get_card_jitter(card: Node3D) -> Dictionary:
	if engine and "organic_card_jitter" in engine and not bool(engine.organic_card_jitter):
		return {"dx": 0.0, "dz": 0.0, "dyaw": 0.0}
	if not is_instance_valid(card):
		return {"dx": 0.0, "dz": 0.0, "dyaw": 0.0}
	if card.has_meta("board_jitter"):
		var cached = card.get_meta("board_jitter")
		if cached is Dictionary: return cached
	var jit := {
		"dx": randf_range(-0.011, 0.011),
		"dz": randf_range(-0.011, 0.011),
		"dyaw": deg_to_rad(randf_range(-1.1, 1.1))
	}
	card.set_meta("board_jitter", jit)
	return jit

func reposition_all_piles() -> void:
	for pid in [1, 2, 3, 4]:
		var lib: Array = engine.library_stack if pid == engine.local_player_id else engine.player_libraries.get(pid, [])
		for i in range(lib.size()):
			var c: Node3D = lib[i]
			if not is_instance_valid(c): continue
			var j := _get_card_jitter(c)
			_start_card_tween(c, Vector3(float(j["dx"]) * 0.6, i * engine.card_thickness, float(j["dz"]) * 0.6), Vector3(0.0, float(j["dyaw"]) * 0.9, 0.0), 0.25)
		var gy: Array = engine.graveyard_stack if pid == engine.local_player_id else engine.player_graveyards.get(pid, [])
		for i in range(gy.size()):
			var c: Node3D = gy[i]
			if not is_instance_valid(c): continue
			var j := _get_card_jitter(c)
			var fan_idx: int = i % 8
			var depth_y: float = float(mini(i, 24)) * 0.0055
			_start_card_tween(c, Vector3(fan_idx * 0.012 + float(j["dx"]) * 0.7, depth_y, fan_idx * 0.014 + float(j["dz"]) * 0.7), Vector3(0.0, float(j["dyaw"]) * 1.1, 0.0), 0.25)
		var ex: Array = engine.exile_stack if pid == engine.local_player_id else engine.player_exile.get(pid, [])
		for i in range(ex.size()):
			var c: Node3D = ex[i]
			if not is_instance_valid(c): continue
			var j := _get_card_jitter(c)
			var fan_idx: int = i % 8
			var depth_y: float = float(mini(i, 24)) * 0.0055
			_start_card_tween(c, Vector3(fan_idx * 0.012 + float(j["dx"]) * 0.7, depth_y, fan_idx * 0.014 + float(j["dz"]) * 0.7), Vector3(0.0, float(j["dyaw"]) * 1.1, 0.0), 0.25)

func _build_card_stacks(cards: Array[Node3D]) -> Array[Array]:
	var stacks: Array[Array] = []
	var group_lookup: Dictionary = {}
	for card in cards:
		if not is_instance_valid(card): continue
		var c_name: String = str(card.card_data.get("name", "Card"))
		var c_tl := MagicRules.get_card_type_line(card.card_data).to_lower()
		var is_dense_ok: bool = ("basic" in c_tl and "land" in c_tl) or ("token" in c_tl) or bool(card.get("is_token"))
		var max_per_stack: int = maxi(6, engine.max_stack_group_size) if is_dense_ok else maxi(1, engine.max_stack_group_size)
		var key: String = "%s|%s" % [c_name, "T" if card.is_tapped else "U"]
		var placed := false
		if group_lookup.has(key):
			var stack_idx: int = int(group_lookup[key])
			if stacks[stack_idx].size() < max_per_stack:
				stacks[stack_idx].append(card)
				placed = true
		if not placed:
			stacks.append([card])
			group_lookup[key] = stacks.size() - 1
	return stacks

func _arrange_split_support_row(left_cards: Array[Node3D], right_cards: Array[Node3D], spacing: float, animated: bool, parent_anchor: Node3D) -> void:
	if left_cards.is_empty():
		_arrange_cards_in_row(right_cards, spacing, 0.0, 0.0, animated, null, parent_anchor)
		return
	if right_cards.is_empty():
		_arrange_cards_in_row(left_cards, spacing, 0.0, 0.0, animated, null, parent_anchor)
		return
	var l_stacks := _build_card_stacks(left_cards)
	var r_stacks := _build_card_stacks(right_cards)
	var max_w: float = minf(engine.max_battlefield_width, 5.3)
	var total_cnt: int = l_stacks.size() + r_stacks.size()
	var gap_extra: float = 0.55
	var act_spacing: float = spacing
	var raw_w: float = float(max(0, total_cnt - 1)) * spacing + gap_extra
	if raw_w > max_w and total_cnt > 1:
		act_spacing = maxf(0.32, (max_w - gap_extra) / float(total_cnt - 1))
	var total_w: float = float(max(0, total_cnt - 1)) * act_spacing + gap_extra
	var cur_x: float = -total_w * 0.5
	for s_idx in range(l_stacks.size()):
		_position_stack_at(l_stacks[s_idx], cur_x, 0.0, 0.0, animated, parent_anchor)
		cur_x += act_spacing
	cur_x += gap_extra
	for s_idx in range(r_stacks.size()):
		_position_stack_at(r_stacks[s_idx], cur_x, 0.0, 0.0, animated, parent_anchor)
		cur_x += act_spacing

func _position_stack_at(stack_cards: Array, base_x: float, y_pos: float, z_pos: float, animated: bool, parent_anchor: Node3D) -> void:
	for j in range(stack_cards.size()):
		var card: Node3D = stack_cards[j]
		if parent_anchor != null and card.get_parent() != parent_anchor:
			var gt := card.global_transform
			card.reparent(parent_anchor, true)
			card.global_transform = gt
		var cascade_offset := Vector3(j * 0.025, j * 0.004, j * 0.025)
		var jit := _get_card_jitter(card)
		var lk_cnt: int = (card.get_meta("linked_exiled_cards") as Array).size() if card.has_meta("linked_exiled_cards") else 0
		var linked_lift: float = (0.010 + 0.010 * float(lk_cnt)) if lk_cnt > 0 else 0.0
		var target_pos := Vector3(base_x + float(jit["dx"]), y_pos + linked_lift, z_pos + float(jit["dz"])) + cascade_offset
		var target_rot := Vector3(0.0, (deg_to_rad(-90.0) if card.is_tapped else 0.0) + float(jit["dyaw"]), 0.0)
		if animated and card.has_meta("_pending_etb_anim"):
			var anim_st := str(card.get_meta("_pending_etb_anim"))
			card.remove_meta("_pending_etb_anim")
			_play_etb_animation(card, target_pos, target_rot, anim_st, parent_anchor)
		elif animated:
			if not _is_etb_tween_active_at(card, target_pos, target_rot):
				_start_card_tween(card, target_pos, target_rot, 0.35)
		else:
			_kill_card_tweens(card)
			card.position = target_pos
			card.rotation = target_rot

func _arrange_cards_in_row(cards: Array[Node3D], spacing: float, y_pos: float, z_pos: float, animated: bool, _tween: Tween, parent_anchor: Node3D = null) -> void:
	var stacks: Array[Array] = []
	var group_lookup: Dictionary = {}

	for card in cards:
		if not is_instance_valid(card): continue
		var c_name: String = str(card.card_data.get("name", "Card"))
		var c_tl := MagicRules.get_card_type_line(card.card_data).to_lower()
		var is_dense_ok: bool = ("basic" in c_tl and "land" in c_tl) or ("token" in c_tl) or bool(card.get("is_token"))
		var max_per_stack: int = maxi(6, engine.max_stack_group_size) if is_dense_ok else maxi(1, engine.max_stack_group_size)
		var key: String = "%s|%s" % [c_name, "T" if card.is_tapped else "U"]

		var placed := false
		if group_lookup.has(key):
			var stack_idx: int = int(group_lookup[key])
			if stacks[stack_idx].size() < max_per_stack:
				stacks[stack_idx].append(card)
				placed = true

		if not placed:
			stacks.append([card])
			group_lookup[key] = stacks.size() - 1

	if stacks.is_empty(): return

	var max_w: float = minf(engine.max_battlefield_width, 5.3)
	var num_stacks: int = stacks.size()
	var sub_rows: Array = [stacks]
	var sub_z_offsets: Array[float] = [0.0]
	if num_stacks > 9:
		var split_at := ceili(float(num_stacks) / 2.0)
		sub_rows = [stacks.slice(0, split_at), stacks.slice(split_at)]
		sub_z_offsets = [-0.28, 0.28]

	for sr_idx in range(sub_rows.size()):
		var sr_stacks: Array = sub_rows[sr_idx]
		var sr_z_off: float = sub_z_offsets[sr_idx]
		var sr_cnt: int = sr_stacks.size()
		var row_width: float = minf(float(max(0, sr_cnt - 1)) * spacing, max_w)
		var actual_spacing: float = row_width / float(max(1, sr_cnt - 1)) if sr_cnt > 1 else spacing
		var start_x: float = -row_width / 2.0

		for s_idx in range(sr_cnt):
			var stack_cards: Array = sr_stacks[s_idx]
			var base_x: float = start_x + (s_idx * actual_spacing)
			for j in range(stack_cards.size()):
				var card: Node3D = stack_cards[j]
				if parent_anchor != null and card.get_parent() != parent_anchor:
					var gt := card.global_transform
					card.reparent(parent_anchor, true)
					card.global_transform = gt
				var cascade_offset := Vector3(j * 0.025, j * 0.004, sr_z_off + j * 0.025)
				var atk_offset := Vector3.ZERO
				if card.is_on_battlefield and bool(card.get("is_attacking")):
					if parent_anchor == null:
						atk_offset = Vector3(0.0, 0.06, -0.65)
					else:
						var dir_local: Vector3 = parent_anchor.to_local(Vector3.ZERO) - parent_anchor.to_local(parent_anchor.global_position)
						dir_local.y = 0.0
						if dir_local.length() > 0.01:
							atk_offset = dir_local.normalized() * 0.65 + Vector3(0.0, 0.06, 0.0)
				var jit := _get_card_jitter(card)
				var lk_cnt: int = (card.get_meta("linked_exiled_cards") as Array).size() if card.has_meta("linked_exiled_cards") else 0
				var att_cnt: int = card.attachments.size() if ("attachments" in card) else 0
				var linked_lift: float = (0.010 + 0.008 * float(lk_cnt)) if lk_cnt > 0 else 0.0
				var att_lift: float = 0.005 * float(att_cnt)
				var target_pos := Vector3(base_x + float(jit["dx"]), y_pos + linked_lift + att_lift, z_pos + float(jit["dz"])) + cascade_offset + atk_offset
				var target_rot := Vector3(0.0, (deg_to_rad(-90.0) if card.is_tapped else 0.0) + float(jit["dyaw"]), 0.0)
				if animated and card.has_meta("_pending_etb_anim"):
					var anim_st := str(card.get_meta("_pending_etb_anim"))
					card.remove_meta("_pending_etb_anim")
					_play_etb_animation(card, target_pos, target_rot, anim_st, parent_anchor)
				elif animated:
					if not _is_etb_tween_active_at(card, target_pos, target_rot):
						_start_card_tween(card, target_pos, target_rot, 0.35)
				else:
					_kill_card_tweens(card)
					card.position = target_pos
					card.rotation = target_rot
				if "attachments" in card and not card.attachments.is_empty():
					for a_idx in range(card.attachments.size()):
						var att: Node3D = card.attachments[a_idx]
						if not is_instance_valid(att): continue
						if parent_anchor != null and att.get_parent() != parent_anchor:
							var gt_att := att.global_transform
							att.reparent(parent_anchor, true)
							att.global_transform = gt_att
						att.is_tapped = false
						var att_pos := target_pos + Vector3(-0.08 * float(a_idx + 1), -0.0045 * float(a_idx + 1), -0.14 * float(a_idx + 1))
						var att_rot := Vector3.ZERO
						if animated:
							_start_card_tween(att, att_pos, att_rot, 0.35)
						else:
							_kill_card_tweens(att)
							att.position = att_pos
							att.rotation = att_rot
				if card.has_meta("linked_exile_proxies"):
					var lp_arr: Array = card.get_meta("linked_exile_proxies")
					for p_i in range(lp_arr.size()):
						var pr: Node3D = lp_arr[p_i]
						if not is_instance_valid(pr): continue
						var stack_step: int = att_cnt + p_i + 1
						var pr_pos := target_pos + Vector3(-0.08 * float(stack_step), -0.005 * float(att_cnt) - 0.008 * float(p_i + 1), -0.14 * float(stack_step))
						if animated:
							_start_card_tween(pr, pr_pos, Vector3.ZERO, 0.35)
						else:
							pr.position = pr_pos
							pr.rotation = Vector3.ZERO

var _next_timestamp_seq: int = 1

func remove_from_battlefield(card_node: Node3D) -> void:
	if card_node and is_instance_valid(card_node) and card_node.has_meta("copy_of_card_data"):
		card_node.remove_meta("copy_of_card_data")
		for cm_k in ["copy_except_nonlegendary", "copy_except_pt", "copy_except_extra_types", "copy_except_extra_keywords", "copy_except_name"]:
			if card_node.has_meta(cm_k): card_node.remove_meta(cm_k)
		if card_node.has_meta("base_card_data_before_copy"):
			var orig_cd: Variant = card_node.get_meta("base_card_data_before_copy")
			card_node.remove_meta("base_card_data_before_copy")
			if orig_cd is Dictionary and not orig_cd.is_empty():
				card_node.card_data = orig_cd.duplicate(true)
				if "parsed_abilities" in card_node:
					card_node.parsed_abilities = OracleParser.parse_oracle_text(str(card_node.card_data.get("oracle_text", "")))
	_release_linked_exile_for_host(card_node)
	var was_on_bf_rem: bool = card_node != null and is_instance_valid(card_node) and bool(card_node.get("is_on_battlefield"))
	if was_on_bf_rem:
		RulesReplacementAndStatic.snapshot_lki(card_node, engine)
	engine.battlefield_lands.erase(card_node)
	engine.battlefield_non_lands.erase(card_node)
	if card_node and is_instance_valid(card_node) and card_node.has_meta("ltb_return_cards"):
		var ltb_arr: Array = card_node.get_meta("ltb_return_cards")
		card_node.remove_meta("ltb_return_cards")
		for ret_c in ltb_arr:
			if is_instance_valid(ret_c):
				move_to_battlefield_from_zone(ret_c, engine.get_card_owner_id(ret_c), false)
	if "attachments" in card_node and not card_node.attachments.is_empty():
		for att in card_node.attachments.duplicate():
			if is_instance_valid(att):
				detach_card(att)
	if card_node.has_meta("control_override_player_id"): card_node.remove_meta("control_override_player_id")
	if "layer_controller_id" in card_node: card_node.layer_controller_id = 0
	if card_node.has_method("clear_counters"): card_node.clear_counters()
	if "is_attacking" in card_node: card_node.is_attacking = false
	if "attacking_target_player_id" in card_node: card_node.attacking_target_player_id = 0
	if "is_blocking" in card_node: card_node.is_blocking = false
	if "blocking_target_creature" in card_node: card_node.blocking_target_creature = null
	if "marked_damage" in card_node: card_node.marked_damage = 0
	if "has_deathtouch_damage" in card_node: card_node.has_deathtouch_damage = false
	if "temp_power_modifier" in card_node: card_node.temp_power_modifier = 0
	if "temp_toughness_modifier" in card_node: card_node.temp_toughness_modifier = 0
	if card_node.has_method("set_combat_status"): card_node.set_combat_status("")
	if was_on_bf_rem and engine and engine.has_method("check_and_queue_triggers"):
		engine.check_and_queue_triggers("LEAVES", card_node)
	update_battlefield_positions(true)
	engine.run_state_based_actions()

func _destroy_if_token(card_node: Node3D, is_exile: bool = false) -> bool:
	if card_node.get("is_token"):
		var w_pos := card_node.global_position
		var was_bf := bool(card_node.get("is_on_battlefield"))
		remove_from_battlefield(card_node)
		engine.active_stack.erase(card_node)
		if _get_eb(): _get_eb().notify_stack(engine.active_stack.size())
		if was_bf and is_instance_valid(engine) and engine.is_inside_tree():
			card_node.is_interactive = false
			if card_node.collision_shape: card_node.collision_shape.disabled = true
			_kill_card_tweens(card_node)
			var col := Color(0.75, 0.45, 1.0, 0.85) if is_exile else Color(0.85, 0.28, 0.25, 0.85)
			_spawn_vfx_ring(w_pos, col, 0.16, 0.78, 0.72)
			_spawn_vfx_motes(w_pos, col, 8, 0.46, 0.52, 0.75)
			var tw := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK if is_exile else Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			tw.tween_property(card_node, "scale", Vector3(0.03, 0.03, 0.03), 0.48)
			tw.tween_property(card_node, "position:y", card_node.position.y + (0.42 if is_exile else 0.24), 0.48)
			tw.tween_property(card_node, "rotation:y", card_node.rotation.y + (PI * 0.85 if is_exile else 0.55), 0.48)
			tw.chain().tween_callback(func():
				if is_instance_valid(card_node): card_node.queue_free()
			)
		else:
			card_node.queue_free()
		return true
	return false

func _erase_from_non_battlefield_zones(card_node: Node3D) -> void:
	if card_node and is_instance_valid(card_node) and card_node.has_method("set_hand_light_layer"):
		card_node.set_hand_light_layer(false)
	engine.graveyard_stack.erase(card_node)
	engine.exile_stack.erase(card_node)
	engine.library_stack.erase(card_node)
	engine.command_zone_cards.erase(card_node)
	engine.active_stack.erase(card_node)
	if card_node in engine.hand_cards:
		engine.hand_cards.erase(card_node)
		update_hand_positions(true)
	for pid in [2, 3, 4]:
		engine.player_graveyards.get(pid, []).erase(card_node)
		engine.player_exile.get(pid, []).erase(card_node)
		engine.player_libraries.get(pid, []).erase(card_node)
		engine.player_command_zones.get(pid, []).erase(card_node)
		var p_hand: Array = engine.player_hands.get(pid, [])
		if card_node in p_hand:
			p_hand.erase(card_node)
			update_opponent_hand_positions(pid, true)

func _is_non_token_bf_attraction(card_node: Node3D) -> bool:
	return card_node != null and is_instance_valid(card_node) and card_node.is_on_battlefield and not bool(card_node.get("is_token")) and MagicRules.is_attraction(card_node.card_data)

func move_to_junkyard(card_node: Node3D) -> void:
	if not is_instance_valid(card_node): return
	var owner_id: int = engine.get_card_owner_id(card_node)
	if card_node.get("attached_to") != null: detach_card(card_node)
	if "attachments" in card_node:
		for att in card_node.attachments.duplicate():
			if is_instance_valid(att): detach_card(att)
	if card_node.has_method("clear_counters"): card_node.clear_counters()
	card_node.is_on_battlefield = false
	card_node.is_tapped = false
	card_node.rotation = Vector3.ZERO
	for arr in [engine.battlefield_lands, engine.battlefield_non_lands, engine.hand_cards, engine.library_stack, engine.graveyard_stack, engine.exile_stack, engine.command_zone_cards, engine.active_stack]:
		if card_node in arr: arr.erase(card_node)
	for d in [engine.player_battlefield_lands, engine.player_battlefield_non_lands, engine.player_hands, engine.player_libraries, engine.player_graveyards, engine.player_exile, engine.player_command_zones]:
		if d.has(owner_id) and card_node in d[owner_id]: d[owner_id].erase(card_node)
	if "player_junkyards" in engine:
		if not engine.player_junkyards.has(owner_id): engine.player_junkyards[owner_id] = []
		var jy: Array = engine.player_junkyards[owner_id]
		if not (card_node in jy): jy.append(card_node)
		var ex_anc: Node3D = engine.exile_anchor if owner_id == engine.local_player_id else engine.player_stations[owner_id]["exile"]
		_animate_to_pile(card_node, ex_anc, (jy.size() - 1) * engine.card_thickness, jy.size() - 1)
		card_node.visible = false
	update_zone_counters()

func move_to_hand(card_node: Node3D) -> void:
	if _handle_meld_leave_battlefield(card_node, "move_to_hand"): return
	if _is_non_token_bf_attraction(card_node):
		move_to_junkyard(card_node)
		return
	if _destroy_if_token(card_node): return
	if _check_commander_redirect(card_node, "Hand", func(c): move_to_hand(c)): return
	remove_from_battlefield(card_node)
	_erase_from_non_battlefield_zones(card_node)

	card_node.is_on_battlefield = false; card_node.is_tapped = false
	if card_node.collision_shape: card_node.collision_shape.disabled = false

	var owner_id: int = engine.get_card_owner_id(card_node)
	var global_trans := card_node.global_transform
	if owner_id == engine.local_player_id:
		card_node.reparent(engine.hand_container, true)
		card_node.global_transform = global_trans
		engine.hand_cards.append(card_node)
		update_hand_positions(true)
	else:
		var opp_cont: Node3D = engine.player_hand_containers.get(owner_id, null)
		if opp_cont:
			card_node.reparent(opp_cont, true)
			card_node.global_transform = global_trans
		engine.player_hands.get(owner_id, []).append(card_node)
		update_opponent_hand_positions(owner_id, true)
	update_zone_counters()

func move_to_top_library(card_node: Node3D) -> void:
	if _handle_meld_leave_battlefield(card_node, "move_to_top_library"): return
	if _is_non_token_bf_attraction(card_node):
		move_to_junkyard(card_node)
		return
	if _destroy_if_token(card_node): return
	if _check_commander_redirect(card_node, "Library", func(c): move_to_top_library(c)): return
	remove_from_battlefield(card_node)
	_erase_from_non_battlefield_zones(card_node)

	card_node.is_on_battlefield = false; card_node.is_tapped = false
	if card_node.has_method("setup_library"): card_node.setup_library()

	var owner_id: int = engine.get_card_owner_id(card_node)
	if owner_id == engine.local_player_id:
		engine.library_stack.append(card_node)
		_animate_to_pile(card_node, engine.library_anchor, (engine.library_stack.size() - 1) * engine.card_thickness)
	else:
		var lib_list: Array = engine.player_libraries.get(owner_id, [])
		lib_list.append(card_node)
		var lib_anc: Node3D = engine.player_stations[owner_id]["library"]
		_animate_to_pile(card_node, lib_anc, (lib_list.size() - 1) * engine.card_thickness)
	update_zone_counters()

func move_to_bottom_library(card_node: Node3D) -> void:
	if _handle_meld_leave_battlefield(card_node, "move_to_bottom_library"): return
	if _is_non_token_bf_attraction(card_node):
		move_to_junkyard(card_node)
		return
	if _destroy_if_token(card_node): return
	if _check_commander_redirect(card_node, "Library", func(c): move_to_bottom_library(c)): return
	remove_from_battlefield(card_node)
	_erase_from_non_battlefield_zones(card_node)

	card_node.is_on_battlefield = false; card_node.is_tapped = false
	if card_node.has_method("setup_library"): card_node.setup_library()

	var owner_id: int = engine.get_card_owner_id(card_node)
	var lib_list: Array = engine.library_stack if owner_id == engine.local_player_id else engine.player_libraries.get(owner_id, [])
	var lib_anc: Node3D = engine.library_anchor if owner_id == engine.local_player_id else engine.player_stations[owner_id]["library"]
	lib_list.insert(0, card_node)
	var global_trans := card_node.global_transform
	card_node.reparent(lib_anc, true)
	card_node.global_transform = global_trans

	for i in range(lib_list.size()):
		var c: Node3D = lib_list[i]
		if is_instance_valid(c):
			_start_card_tween(c, Vector3(0.0, i * engine.card_thickness, 0.0), Vector3(0.0, 0.0, PI), 0.35)
	update_zone_counters()

func move_to_command_zone(card_node: Node3D) -> void:
	if card_node and is_instance_valid(card_node) and card_node.has_meta("cmd_sba_declined"):
		card_node.remove_meta("cmd_sba_declined")
	if _destroy_if_token(card_node): return
	_erase_from_non_battlefield_zones(card_node)
	remove_from_battlefield(card_node)

	card_node.is_on_battlefield = false; card_node.is_tapped = false
	if card_node.collision_shape: card_node.collision_shape.disabled = false
	if card_node.has_method("make_active"): card_node.make_active(card_node.card_data)

	var owner_id: int = engine.get_card_owner_id(card_node)
	var cmd_list: Array = engine.command_zone_cards if owner_id == engine.local_player_id else engine.player_command_zones.get(owner_id, [])
	var cmd_anc: Node3D = engine.command_zone_anchor if owner_id == engine.local_player_id else engine.player_stations[owner_id]["command_zone"]
	if not card_node in cmd_list: cmd_list.append(card_node)

	var global_trans := card_node.global_transform
	card_node.reparent(cmd_anc, true)
	card_node.global_transform = global_trans

	var idx: int = cmd_list.find(card_node)
	_start_card_tween(card_node, Vector3(idx * 0.7, 0.0, 0.0), Vector3.ZERO, 0.35)

	if engine.has_method("update_command_zone_frame"): engine.update_command_zone_frame(owner_id)
	update_zone_counters(); update_commander_tax_counter()
	if _get_eb(): _get_eb().notify_stack(engine.active_stack.size())

func announce_spell_to_stack(card_node: Node3D) -> void:
	if not is_instance_valid(card_node): return
	if card_node.has_meta("_cast_announced_on_stack") and bool(card_node.get_meta("_cast_announced_on_stack")):
		return
	var origin := "hand"
	if card_node in engine.command_zone_cards: origin = "command"
	elif card_node in engine.graveyard_stack: origin = "graveyard"
	elif card_node in engine.exile_stack: origin = "exile"
	card_node.set_meta("_cast_origin_zone", origin)
	card_node.set_meta("_cast_announced_on_stack", true)
	remove_from_battlefield(card_node)
	engine.graveyard_stack.erase(card_node); engine.hand_cards.erase(card_node); engine.command_zone_cards.erase(card_node); engine.exile_stack.erase(card_node)
	var owner_id: int = engine.get_card_owner_id(card_node)
	if owner_id != engine.local_player_id:
		engine.player_hands.get(owner_id, []).erase(card_node)
		engine.player_command_zones.get(owner_id, []).erase(card_node)
		update_opponent_hand_positions(owner_id, true)
	card_node.is_on_battlefield = false; card_node.is_tapped = false
	if card_node.collision_shape: card_node.collision_shape.disabled = false
	if card_node.has_method("set_highlight"): card_node.set_highlight(true)
	if not (card_node in engine.active_stack):
		engine.active_stack.append(card_node)
	var global_trans := card_node.global_transform
	card_node.reparent(engine.central_stack_anchor, true)
	card_node.global_transform = global_trans
	update_hand_positions(true)
	var idx: int = maxi(0, engine.active_stack.size() - 1)
	_start_card_tween(card_node, Vector3(idx * 0.2, idx * 0.03, idx * 0.2), Vector3(0, deg_to_rad(idx * 5.0), 0), 0.25)
	update_zone_counters()

func cancel_announced_spell(card_node: Node3D) -> void:
	if not is_instance_valid(card_node): return
	var origin := str(card_node.get_meta("_cast_origin_zone")) if card_node.has_meta("_cast_origin_zone") else "hand"
	for mk in ["_cast_origin_zone", "_cast_announced_on_stack", "chosen_target", "target_requirement", "target_requirements", "target_divisions", "chosen_x", "was_kicked", "kicked_count", "replicate_count", "squad_count", "cast_buyback", "cast_offspring", "cast_overload", "cast_cleave", "cast_evoke", "cast_dash", "cast_blitz", "cast_bestow", "cast_prototype", "cast_impending", "cast_surge", "cast_spectacle", "cast_sneak", "cast_warp", "cast_web_slinging", "spliced_oracle_texts", "used_teamwork", "chosen_modal_text", "_alt_cost_chosen", "gift_prompted", "gift_promised"]:
		if card_node.has_meta(mk): card_node.remove_meta(mk)
	if card_node.has_method("set_highlight"): card_node.set_highlight(false)
	engine.active_stack.erase(card_node)
	if origin == "command": move_to_command_zone(card_node)
	elif origin == "graveyard": move_to_graveyard(card_node)
	elif origin == "exile": move_to_exile(card_node)
	else: move_to_hand(card_node)
	update_zone_counters()
	if _get_eb(): _get_eb().notify_stack(engine.active_stack.size())

func finalize_announced_spell_cast(card_node: Node3D) -> void:
	if not is_instance_valid(card_node): return
	var _orig_z := str(card_node.get_meta("_cast_origin_zone")) if card_node.has_meta("_cast_origin_zone") else ("hand" if bool(card_node.get_meta("cast_from_hand", false)) else "")
	if not _orig_z.is_empty():
		card_node.set_meta("_last_cast_origin_zone", _orig_z)
	for mk in ["_cast_origin_zone", "_cast_announced_on_stack"]:
		if card_node.has_meta(mk): card_node.remove_meta(mk)
	if not (card_node in engine.active_stack):
		announce_spell_to_stack(card_node)
		for mk2 in ["_cast_origin_zone", "_cast_announced_on_stack"]:
			if card_node.has_meta(mk2): card_node.remove_meta(mk2)
	engine.turn_manager.priority_passes_count = 0
	var sp_tgt: Variant = card_node.get_meta("chosen_target") if card_node.has_meta("chosen_target") else null
	var sp_tdesc: String = engine.describe_target_for_log(sp_tgt) if engine.has_method("describe_target_for_log") else ""
	engine.event_ledger.log_event(GameEventLedger.EventType.STACK_PUSHED, {"kind": "spell", "player_id": engine.get_card_owner_id(card_node), "card_name": card_node.card_data.get("name", ""), "target_desc": sp_tdesc})
	update_zone_counters()
	if _get_eb(): _get_eb().notify_stack(engine.active_stack.size())
	if engine.has_method("record_match_stat"): engine.record_match_stat(engine.get_card_owner_id(card_node), "spells_cast", 1)
	engine.check_and_queue_triggers("CAST", card_node)
	if engine.has_method("on_spell_cast_mechanics"): engine.on_spell_cast_mechanics(card_node)

func move_to_stack(card_node: Node3D) -> void:
	announce_spell_to_stack(card_node)
	finalize_announced_spell_cast(card_node)

func _check_commander_redirect(card_node: Node3D, dest_name: String, leave_fn: Callable) -> bool:
	if not card_node or not is_instance_valid(card_node): return false
	if not (card_node.has_meta("is_commander") and bool(card_node.get_meta("is_commander"))): return false
	if card_node.has_meta("cmd_redirect_resolved"):
		card_node.remove_meta("cmd_redirect_resolved")
		return false
	var owner_id: int = engine.get_card_owner_id(card_node)
	if owner_id != engine.local_player_id:
		move_to_command_zone(card_node)
		return true
	if engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
		var c_name := str(card_node.card_data.get("name", "Commander"))
		engine.hud_manager.open_choice_popup(
			"COMMANDER ZONE REDIRECT (%s)" % c_name.to_upper(),
			["Return to Command Zone", "Leave in %s" % dest_name],
			func(idx: int):
				if not is_instance_valid(card_node): return
				if idx == 0:
					move_to_command_zone(card_node)
				else:
					card_node.set_meta("cmd_redirect_resolved", true)
					leave_fn.call(card_node)
				engine.sync_network_state()
		)
		return true
	return false

func move_to_graveyard(card_node: Node3D) -> void:
	if _handle_meld_leave_battlefield(card_node, "move_to_graveyard"): return
	if _is_non_token_bf_attraction(card_node):
		move_to_junkyard(card_node)
		return
	if card_node and is_instance_valid(card_node):
		if card_node.has_meta("exiled_under_card"): card_node.remove_meta("exiled_under_card")
		if card_node.has_method("set_exiled_under_tint"): card_node.set_exiled_under_tint(false)
	if card_node and is_instance_valid(card_node) and RulesReplacementAndStatic.should_exile_instead_of_graveyard(card_node, engine):
		move_to_exile(card_node)
		return
	if card_node and is_instance_valid(card_node) and card_node.is_on_battlefield and "attachments" in card_node:
		for att_c in card_node.attachments.duplicate():
			if is_instance_valid(att_c) and att_c.has_method("has_keyword") and (bool(att_c.has_keyword("umbra armor")) or bool(att_c.has_keyword("totem armor"))):
				if "marked_damage" in card_node: card_node.marked_damage = 0
				detach_card(att_c)
				move_to_graveyard(att_c)
				return
	if card_node and is_instance_valid(card_node) and card_node.is_on_battlefield and card_node.has_method("get_named_counter") and card_node.get_named_counter("finality") > 0:
		move_to_exile(card_node)
		return
	var was_bf_any: bool = card_node != null and is_instance_valid(card_node) and card_node.is_on_battlefield
	if was_bf_any and "permanents_put_into_graveyard_this_turn" in engine:
		engine.permanents_put_into_graveyard_this_turn += 1
	if was_bf_any and not bool(card_node.get("is_token")):
		var gy_wpos := card_node.global_position
		_spawn_vfx_ring(gy_wpos, Color(0.82, 0.22, 0.20, 0.80), 0.16, 0.82, 0.85)
		_spawn_vfx_motes(gy_wpos, Color(0.70, 0.25, 0.22, 0.80), 8, 0.44, 0.48, 0.85)
	var f_wbc: int = int(card_node.get("active_face_index")) if "active_face_index" in card_node else 0
	var was_bf_creature: bool = was_bf_any and MagicRules.is_creature(card_node.card_data, f_wbc, card_node)
	if was_bf_creature and card_node.has_meta("blitz_draw_on_death") and bool(card_node.get_meta("blitz_draw_on_death")):
		card_node.remove_meta("blitz_draw_on_death")
		var b_ctrl: int = engine.get_card_controller_id(card_node)
		if b_ctrl == engine.local_player_id: engine.draw_card()
		else: engine._draw_opponent_card(b_ctrl)
	var pre_ctr: int = int(card_node.get("counter_amount")) if (card_node and "counter_amount" in card_node) else 0
	if was_bf_creature and "parsed_abilities" in card_node:
		var pa_gy: Dictionary = card_node.parsed_abilities
		var kw_n_gy: Dictionary = pa_gy.get("kw_numbers", {})
		var gy_ctrl: int = engine.get_card_controller_id(card_node)
		var aft_n: int = int(kw_n_gy.get("afterlife", 0))
		if aft_n > 0 and engine.has_method("_spawn_new_token"):
			engine._spawn_new_token({"name": "Spirit", "type_line": "Token Creature — Spirit", "power": "1", "toughness": "1", "colors": ["W", "B"], "oracle_text": "Flying"}, aft_n, gy_ctrl)
		var mod_n: int = int(kw_n_gy.get("modular", 0))
		if mod_n > 0 and pre_ctr > 0:
			for p in engine.battlefield_non_lands:
				if is_instance_valid(p) and p != card_node and engine.get_card_controller_id(p) == gy_ctrl and "artifact" in MagicRules.get_card_type_line(p.card_data).to_lower() and MagicRules.is_creature(p.card_data, 0, p):
					if p.has_method("modify_counters"): p.modify_counters(pre_ctr)
					break
		if card_node.has_meta("haunted_by_cards"):
			var h_list: Array = card_node.get_meta("haunted_by_cards")
			card_node.remove_meta("haunted_by_cards")
			for h_c in h_list:
				if is_instance_valid(h_c) and engine.has_method("_trigger_haunt_effect"):
					engine._trigger_haunt_effect(h_c as Node3D)
		var ss_n: int = int(kw_n_gy.get("soulshift", 0))
		if ss_n > 0:
			var gy_pool: Array = engine.graveyard_stack if gy_ctrl == engine.local_player_id else engine.player_graveyards.get(gy_ctrl, [])
			for gc in gy_pool:
				if is_instance_valid(gc) and "spirit" in MagicRules.get_card_type_line(gc.card_data).to_lower() and int(float(gc.card_data.get("cmc", 0.0))) <= ss_n:
					move_to_hand(gc)
					break
	var pre_ol: String = str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "")).to_lower() if card_node else ""
	if _destroy_if_token(card_node): return
	remove_from_battlefield(card_node)
	_erase_from_non_battlefield_zones(card_node)
	card_node.is_on_battlefield = false; card_node.is_tapped = false
	if card_node.collision_shape: card_node.collision_shape.disabled = false

	if card_node.has_method("make_active"): card_node.make_active(card_node.card_data)
	if was_bf_any and card_node.has_meta("earthbent") and bool(card_node.get_meta("earthbent")) and not bool(card_node.get("is_token")):
		var eb_owner: int = int(card_node.get_meta("earthbent_owner_id")) if card_node.has_meta("earthbent_owner_id") else engine.get_card_owner_id(card_node)
		_clear_earthbend_state(card_node)
		move_to_battlefield_from_zone(card_node, eb_owner, true)
		return
	if was_bf_creature and not bool(card_node.get("is_token")):
		var has_undying: bool = (card_node.has_method("has_keyword") and bool(card_node.has_keyword("undying"))) or ("undying" in pre_ol)
		var has_persist: bool = (card_node.has_method("has_keyword") and bool(card_node.has_keyword("persist"))) or ("persist" in pre_ol)
		if has_undying and pre_ctr <= 0:
			move_to_battlefield_from_zone(card_node, engine.get_card_owner_id(card_node), false)
			if card_node.has_method("modify_counters"): card_node.modify_counters(1)
			return
		elif has_persist and pre_ctr >= 0:
			move_to_battlefield_from_zone(card_node, engine.get_card_owner_id(card_node), false)
			if card_node.has_method("modify_counters"): card_node.modify_counters(-1)
			return
	var owner_id: int = engine.get_card_owner_id(card_node)
	if owner_id == engine.local_player_id:
		engine.graveyard_stack.append(card_node)
		_animate_to_pile(card_node, engine.graveyard_anchor, (engine.graveyard_stack.size() - 1) * engine.card_thickness, engine.graveyard_stack.size() - 1)
	else:
		var gy_list: Array = engine.player_graveyards.get(owner_id, [])
		gy_list.append(card_node)
		var gy_anc: Node3D = engine.player_stations[owner_id]["graveyard"]
		_animate_to_pile(card_node, gy_anc, (gy_list.size() - 1) * engine.card_thickness, gy_list.size() - 1)
	if was_bf_any and card_node.has_method("has_keyword") and bool(card_node.has_keyword("haunt")) and not bool(card_node.get("is_token")) and engine.has_method("_begin_haunt_exile"):
		engine._begin_haunt_exile(card_node)
	if was_bf_creature and engine.has_method("_check_recover_triggers"):
		engine._check_recover_triggers(owner_id, card_node)
	if card_node.has_method("refresh_visual_status"): card_node.refresh_visual_status()
	update_zone_counters()

func _update_linked_exile_for_host(host_node: Node3D) -> void:
	if not is_instance_valid(host_node): return
	if host_node.has_meta("linked_exile_proxies"):
		var old_proxies: Array = host_node.get_meta("linked_exile_proxies")
		for op in old_proxies:
			if op is Node and is_instance_valid(op):
				op.queue_free()
		host_node.remove_meta("linked_exile_proxies")
	if not host_node.is_on_battlefield or not host_node.has_meta("linked_exiled_cards"):
		return
	var host_parent := host_node.get_parent()
	if host_parent == null: return
	var lk: Array = host_node.get_meta("linked_exiled_cards")
	var new_proxies: Array = []
	for c_v in lk:
		if not (c_v is Node3D) or not is_instance_valid(c_v): continue
		var cn := c_v as Node3D
		var c_own: int = engine.get_card_owner_id(cn)
		var in_ex: bool = (cn in engine.exile_stack) if c_own == engine.local_player_id else (cn in engine.player_exile.get(c_own, []))
		if not in_ex: continue
		var proxy: Node3D = engine._instantiate_card()
		proxy.card_data = cn.card_data.duplicate(true)
		proxy.set_meta("is_exiled_proxy", true)
		host_parent.add_child(proxy)
		if proxy.has_method("setup"): proxy.setup(proxy.card_data)
		if proxy.has_method("make_active"): proxy.make_active(proxy.card_data)
		engine.connect_card_signals(proxy)
		if proxy.collision_shape: proxy.collision_shape.disabled = false
		if proxy.has_method("set_exiled_under_tint"):
			proxy.set_exiled_under_tint(true)
		new_proxies.append(proxy)
	if not new_proxies.is_empty():
		host_node.set_meta("linked_exile_proxies", new_proxies)
		var min_host_y := 0.010 + 0.010 * float(new_proxies.size())
		if host_node.position.y < min_host_y:
			host_node.position.y = min_host_y
		for p_i in range(new_proxies.size()):
			var pr: Node3D = new_proxies[p_i]
			pr.position = host_node.position + Vector3(-0.08 * float(p_i + 1), -0.010 * float(p_i + 1), -0.14 * float(p_i + 1))
			pr.rotation = Vector3.ZERO

func _release_linked_exile_for_host(host_node: Node3D) -> void:
	if not is_instance_valid(host_node): return
	if host_node.has_meta("linked_exile_proxies"):
		var old_proxies: Array = host_node.get_meta("linked_exile_proxies")
		for op in old_proxies:
			if op is Node and is_instance_valid(op):
				op.queue_free()
		host_node.remove_meta("linked_exile_proxies")
	if host_node.has_meta("linked_exiled_cards"):
		var lk: Array = host_node.get_meta("linked_exiled_cards")
		for c_v in lk:
			if c_v is Node3D and is_instance_valid(c_v):
				var cn := c_v as Node3D
				if cn.has_meta("exiled_under_card"): cn.remove_meta("exiled_under_card")
				if cn.has_method("set_exiled_under_tint"): cn.set_exiled_under_tint(false)

func _clear_earthbend_state(card_node: Node3D) -> void:
	if card_node.has_meta("earthbent"): card_node.remove_meta("earthbent")
	if card_node.has_meta("earthbent_owner_id"): card_node.remove_meta("earthbent_owner_id")
	if card_node.has_meta("base_pt_override"): card_node.remove_meta("base_pt_override")
	if card_node.has_meta("perm_granted_keywords"): card_node.remove_meta("perm_granted_keywords")
	if "type_overrides" in card_node: card_node.type_overrides.erase("Creature")

func move_to_exile(card_node: Node3D) -> void:
	if _handle_meld_leave_battlefield(card_node, "move_to_exile"): return
	if _get_eb(): _get_eb().play_sfx("exile")
	var was_bf_ex: bool = card_node != null and is_instance_valid(card_node) and card_node.is_on_battlefield
	if _destroy_if_token(card_node, true): return
	if was_bf_ex:
		var ex_wpos := card_node.global_position
		_spawn_vfx_ring(ex_wpos, Color(0.68, 0.42, 1.0, 0.88), 0.14, 0.94, 0.90)
		_spawn_vfx_motes(ex_wpos, Color(0.82, 0.65, 1.0, 0.88), 10, 0.48, 0.72, 0.90)
		card_node.set_meta("_exile_arc", true)

	remove_from_battlefield(card_node)
	_erase_from_non_battlefield_zones(card_node)

	card_node.is_on_battlefield = false; card_node.is_tapped = false
	if card_node.collision_shape: card_node.collision_shape.disabled = false

	if card_node.has_method("make_active"): card_node.make_active(card_node.card_data)
	if was_bf_ex and card_node.has_meta("earthbent") and bool(card_node.get_meta("earthbent")) and not bool(card_node.get("is_token")):
		var eb_owner_ex: int = int(card_node.get_meta("earthbent_owner_id")) if card_node.has_meta("earthbent_owner_id") else engine.get_card_owner_id(card_node)
		_clear_earthbend_state(card_node)
		move_to_battlefield_from_zone(card_node, eb_owner_ex, true)
		return
	var owner_id: int = engine.get_card_owner_id(card_node)
	if owner_id == engine.local_player_id:
		if not (card_node in engine.exile_stack): engine.exile_stack.append(card_node)
	else:
		var ex_list: Array = engine.player_exile.get(owner_id, [])
		if not (card_node in ex_list): ex_list.append(card_node)

	if card_node.has_method("set_exiled_under_tint"): card_node.set_exiled_under_tint(false)
	if owner_id == engine.local_player_id:
		_animate_to_pile(card_node, engine.exile_anchor, (engine.exile_stack.size() - 1) * engine.card_thickness, engine.exile_stack.size() - 1)
	else:
		var ex_list2: Array = engine.player_exile.get(owner_id, [])
		var ex_anc: Node3D = engine.player_stations[owner_id]["exile"]
		_animate_to_pile(card_node, ex_anc, (ex_list2.size() - 1) * engine.card_thickness, ex_list2.size() - 1)
	var host_node: Node3D = card_node.get_meta("exiled_under_card") if card_node.has_meta("exiled_under_card") else null
	if host_node != null and is_instance_valid(host_node) and host_node.is_on_battlefield:
		_update_linked_exile_for_host(host_node)
	elif card_node.has_meta("exiled_under_card"):
		card_node.remove_meta("exiled_under_card")
	if card_node.has_method("refresh_visual_status"): card_node.refresh_visual_status()
	update_zone_counters()

func _kill_card_tweens(card_node: Node3D) -> void:
	if not is_instance_valid(card_node): return
	if card_node.has_meta("_etb_tween_target"):
		card_node.remove_meta("_etb_tween_target")
	for meta_k in ["_zone_tween", "_attach_tween"]:
		if card_node.has_meta(meta_k):
			var old_tw: Variant = card_node.get_meta(meta_k)
			if old_tw is Tween and (old_tw as Tween).is_valid():
				(old_tw as Tween).kill()
			card_node.remove_meta(meta_k)

func tag_etb_animation(card_node: Node3D, origin: String = "stack") -> void:
	if not card_node or not is_instance_valid(card_node): return
	if origin == "graveyard":
		card_node.set_meta("_pending_etb_anim", "reanimate")
		return
	var candidates: Array[String] = []
	if card_node.has_method("has_keyword"):
		for kw_map in [
			["flying", "flying"],
			["trample", "trample"],
			["haste", "haste"],
			["flash", "flash"],
			["menace", "shadow_creep"],
			["deathtouch", "shadow_creep"],
			["intimidate", "shadow_creep"],
			["fear", "shadow_creep"],
			["indestructible", "radiant_slam"],
			["vigilance", "radiant_slam"],
			["first strike", "radiant_slam"],
			["double strike", "radiant_slam"],
			["lifelink", "radiant_slam"],
			["reach", "flying"],
		]:
			if bool(card_node.has_keyword(kw_map[0])) and not (kw_map[1] in candidates):
				candidates.append(kw_map[1])
	if not candidates.is_empty():
		card_node.set_meta("_pending_etb_anim", candidates[randi() % candidates.size()])
	elif origin == "token":
		card_node.set_meta("_pending_etb_anim", "token_pop")
	else:
		card_node.set_meta("_pending_etb_anim", "standard")

func _spawn_vfx_ring(world_pos: Vector3, col: Color, start_r: float = 0.16, end_r: float = 0.85, duration: float = 0.70, y_lift: float = 0.025) -> void:
	if not is_instance_valid(engine) or not engine.is_inside_tree(): return
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.50
	tm.rings = 24
	tm.ring_segments = 12
	mi.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = false
	mat.albedo_color = col
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	engine.add_child(mi)
	mi.global_position = world_pos + Vector3(0.0, y_lift, 0.0)
	mi.scale = Vector3(start_r, 0.25, start_r)
	var tw := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "scale", Vector3(end_r, 0.15, end_r), duration)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(func():
		if is_instance_valid(mi): mi.queue_free()
	)

func _spawn_vfx_motes(world_pos: Vector3, col: Color, count: int = 8, spread: float = 0.45, rise: float = 0.55, duration: float = 0.65) -> void:
	if not is_instance_valid(engine) or not engine.is_inside_tree(): return
	for i in range(count):
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.032
		sm.height = 0.064
		mi.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = col
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		engine.add_child(mi)
		var ang := (TAU / float(maxi(1, count))) * float(i) + randf_range(-0.25, 0.25)
		var r_off := randf_range(0.10, spread * 0.55)
		mi.global_position = world_pos + Vector3(cos(ang) * r_off, 0.03, sin(ang) * r_off)
		var end_pos := world_pos + Vector3(cos(ang) * spread, rise * randf_range(0.6, 1.25), sin(ang) * spread)
		var tw := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "global_position", end_pos, duration)
		tw.tween_property(mi, "scale", Vector3(0.15, 0.15, 0.15), duration)
		tw.tween_property(mat, "albedo_color:a", 0.0, duration)
		tw.chain().tween_callback(func():
			if is_instance_valid(mi): mi.queue_free()
		)

func _is_etb_tween_active_at(card_node: Node3D, target_pos: Vector3, target_rot: Vector3) -> bool:
	if not is_instance_valid(card_node) or not card_node.has_meta("_etb_tween_target"):
		return false
	var tw: Variant = card_node.get_meta("_zone_tween") if card_node.has_meta("_zone_tween") else null
	if not (tw is Tween) or not (tw as Tween).is_valid():
		card_node.remove_meta("_etb_tween_target")
		return false
	var tgt: Variant = card_node.get_meta("_etb_tween_target")
	if tgt is Dictionary:
		var p: Vector3 = tgt.get("pos", Vector3.ZERO)
		var r: Vector3 = tgt.get("rot", Vector3.ZERO)
		if p.distance_to(target_pos) < 0.02 and r.distance_to(target_rot) < 0.02:
			return true
	return false

func _play_etb_animation(card: Node3D, target_pos: Vector3, target_rot: Vector3, anim_style: String, parent_anchor: Node3D) -> void:
	if not is_instance_valid(card) or not is_instance_valid(engine): return
	_kill_card_tweens(card)
	card.set_meta("_etb_tween_target", {"pos": target_pos, "rot": target_rot})
	var world_target := parent_anchor.to_global(target_pos) if parent_anchor != null else card.to_global(target_pos)
	match anim_style:
		"reanimate":
			card.position = target_pos + Vector3(0.0, -0.55, 0.28)
			card.rotation = target_rot + Vector3(deg_to_rad(32.0), 0.0, deg_to_rad(-8.0))
			_spawn_vfx_ring(world_target, Color(0.32, 0.85, 0.42, 0.78), 0.18, 0.95, 1.15)
			_spawn_vfx_motes(world_target, Color(0.45, 0.92, 0.50, 0.85), 10, 0.55, 0.70, 1.15)
			var tw := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "position", target_pos, 1.15)
			tw.tween_property(card, "rotation", target_rot, 1.15)
			card.set_meta("_zone_tween", tw)
		"flying":
			card.position = target_pos + Vector3(0.18, 1.85, -0.35)
			card.rotation = target_rot + Vector3(deg_to_rad(-14.0), 0.0, deg_to_rad(14.0))
			_spawn_vfx_motes(world_target + Vector3(0.0, 0.35, 0.0), Color(0.70, 0.90, 1.0, 0.75), 6, 0.45, 0.50, 0.95)
			var tw := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tw.tween_property(card, "position", target_pos, 1.05)
			tw.tween_property(card, "rotation", target_rot, 1.05)
			card.set_meta("_zone_tween", tw)
		"trample":
			card.position = target_pos + Vector3(0.0, 1.45, 0.0)
			card.rotation = target_rot + Vector3(deg_to_rad(8.0), 0.0, 0.0)
			var tw := engine.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_property(card, "position", target_pos, 0.28)
			tw.parallel().tween_property(card, "rotation", target_rot, 0.28)
			tw.tween_callback(func():
				_spawn_vfx_ring(world_target, Color(0.72, 0.46, 0.22, 0.88), 0.22, 1.18, 1.05)
				_spawn_vfx_ring(world_target, Color(0.32, 0.20, 0.10, 0.72), 0.14, 0.85, 1.20)
				_spawn_vfx_motes(world_target, Color(0.65, 0.48, 0.28, 0.85), 10, 0.68, 0.38, 0.95)
				if is_instance_valid(card):
					card.scale = Vector3(1.10, 1.0, 1.10)
					var b_tw := engine.create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
					b_tw.tween_property(card, "scale", Vector3.ONE, 0.48)
			)
			card.set_meta("_zone_tween", tw)
		"haste":
			card.position = target_pos + Vector3(-1.35, 0.14, 1.05)
			card.rotation = target_rot + Vector3(0.0, 0.0, deg_to_rad(-12.0))
			_spawn_vfx_motes(world_target, Color(1.0, 0.48, 0.14, 0.90), 8, 0.58, 0.32, 0.68)
			var tw := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "position", target_pos, 0.36)
			tw.tween_property(card, "rotation", target_rot, 0.38)
			card.set_meta("_zone_tween", tw)
		"flash":
			card.position = target_pos + Vector3(0.0, 0.22, 0.0)
			card.rotation = target_rot
			card.scale = Vector3(0.35, 0.35, 0.35)
			_spawn_vfx_ring(world_target, Color(0.32, 0.92, 1.0, 0.92), 0.15, 0.98, 0.68)
			var tw := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "position", target_pos, 0.45)
			tw.tween_property(card, "scale", Vector3.ONE, 0.45)
			card.set_meta("_zone_tween", tw)
		"shadow_creep":
			card.position = target_pos + Vector3(0.0, 0.02, -0.48)
			card.rotation = target_rot + Vector3(deg_to_rad(-10.0), 0.0, 0.0)
			_spawn_vfx_ring(world_target, Color(0.45, 0.14, 0.42, 0.78), 0.18, 0.85, 0.85)
			var tw := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "position", target_pos, 0.75)
			tw.tween_property(card, "rotation", target_rot, 0.75)
			card.set_meta("_zone_tween", tw)
		"radiant_slam":
			card.position = target_pos + Vector3(0.0, 0.95, 0.0)
			card.rotation = target_rot
			_spawn_vfx_ring(world_target, Color(1.0, 0.88, 0.45, 0.85), 0.20, 0.95, 0.85)
			var tw := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "position", target_pos, 0.68)
			card.set_meta("_zone_tween", tw)
		"token_pop":
			card.position = target_pos + Vector3(0.0, 0.28, 0.0)
			card.rotation = target_rot
			card.scale = Vector3(0.25, 0.25, 0.25)
			_spawn_vfx_ring(world_target, Color(0.55, 0.82, 1.0, 0.75), 0.12, 0.78, 0.68)
			var tw := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "position", target_pos, 0.55)
			tw.tween_property(card, "scale", Vector3.ONE, 0.55)
			card.set_meta("_zone_tween", tw)
		_:
			_tween_bezier_arc(card, target_pos, target_rot, 0.48, 0.58)

func _start_card_tween(card_node: Node3D, target_pos: Vector3, target_rot: Vector3, duration: float = 0.35) -> void:
	if not is_instance_valid(card_node) or not is_instance_valid(engine): return
	_kill_card_tweens(card_node)
	var tw := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(card_node, "position", target_pos, duration)
	tw.tween_property(card_node, "rotation", target_rot, duration)
	card_node.set_meta("_zone_tween", tw)

func _tween_bezier_arc(card_node: Node3D, target_pos: Vector3, target_rot: Vector3, arc_height: float = 0.45, duration: float = 0.34) -> void:
	if not is_instance_valid(card_node) or not is_instance_valid(engine):
		return
	_kill_card_tweens(card_node)
	var start_pos: Vector3 = card_node.position
	var start_rot: Vector3 = card_node.rotation
	var ctrl_pos: Vector3 = start_pos.lerp(target_pos, 0.5) + Vector3(0.0, arc_height, 0.0)
	var card_id: int = card_node.get_instance_id()
	var tw := engine.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	card_node.set_meta("_zone_tween", tw)
	tw.tween_method(func(t: float):
		var c_ref := instance_from_id(card_id) as Node3D
		if c_ref == null or not is_instance_valid(c_ref): return
		var p1 := start_pos.lerp(ctrl_pos, t)
		var p2 := ctrl_pos.lerp(target_pos, t)
		c_ref.position = p1.lerp(p2, t)
		c_ref.rotation = start_rot.lerp(target_rot, t)
	, 0.0, 1.0, duration)

func _animate_to_pile(card_node: Node3D, anchor: Node3D, y_offset: float, stack_index: int = 0) -> void:
	_kill_card_tweens(card_node)
	var global_trans := card_node.global_transform
	card_node.reparent(anchor, true)
	card_node.global_transform = global_trans

	if bool(card_node.get("in_library")):
		_start_card_tween(card_node, Vector3(0.0, y_offset, 0.0), Vector3(0.0, 0.0, PI), 0.35)
		return
	var fan_idx: int = stack_index % 8
	var depth_y: float = maxf(y_offset, float(mini(stack_index, 24)) * 0.0055)
	var yaw_j: float = float(((stack_index * 37) % 9) - 4) * 0.014
	var p_jit := _get_card_jitter(card_node)
	var fan_pos := Vector3(fan_idx * 0.012 + float(p_jit["dx"]) * 0.85, depth_y, fan_idx * 0.014 + float(p_jit["dz"]) * 0.85)
	var target_rot := Vector3(0.0, yaw_j + float(p_jit["dyaw"]) * 1.35, 0.0)
	if card_node.has_meta("_exile_arc"):
		card_node.remove_meta("_exile_arc")
		_tween_bezier_arc(card_node, fan_pos, target_rot + Vector3(0.0, TAU * 0.25, 0.0), 0.85, 0.78)
	else:
		_tween_bezier_arc(card_node, fan_pos, target_rot, 0.50, 0.60)

func move_to_battlefield_from_zone(card_node: Node3D, controller_id: int, enter_tapped: bool = false) -> void:
	if card_node and is_instance_valid(card_node):
		_next_timestamp_seq += 1
		card_node.set_meta("timestamp_seq", _next_timestamp_seq)
	if not card_node or not is_instance_valid(card_node): return
	var from_gy: bool = (card_node in engine.graveyard_stack)
	if not from_gy:
		for pid_g in [2, 3, 4]:
			if card_node in engine.player_graveyards.get(pid_g, []):
				from_gy = true; break
	var from_lib: bool = (card_node in engine.library_stack)
	if not from_lib:
		for pid_l in [2, 3, 4]:
			if card_node in engine.player_libraries.get(pid_l, []):
				from_lib = true; break
	var z_src := "graveyard" if from_gy else ("library" if from_lib else "exile")
	if not RulesReplacementAndStatic.can_enter_from_zone(card_node, z_src, engine):
		if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
			engine.hud_manager.show_toast("Cannot enter the battlefield from %s" % z_src, Color(0.95, 0.55, 0.30, 1.0))
		return
	engine.graveyard_stack.erase(card_node)
	engine.library_stack.erase(card_node)
	engine.exile_stack.erase(card_node)
	engine.hand_cards.erase(card_node)
	for pid in [1, 2, 3, 4]:
		engine.player_graveyards.get(pid, []).erase(card_node)
		engine.player_exile.get(pid, []).erase(card_node)
		engine.player_hands.get(pid, []).erase(card_node)
	card_node.set_meta("owner_id", controller_id)

	var is_land_card := MagicRules.is_land(card_node.card_data)
	var target_parent: Node3D = engine
	if controller_id != engine.local_player_id and engine.player_stations.has(controller_id):
		target_parent = engine.player_stations[controller_id]["lands_anchor"] if is_land_card else engine.player_stations[controller_id]["non_lands_anchor"]

	_kill_card_tweens(card_node)
	var gt := card_node.global_transform
	card_node.reparent(target_parent, true)
	card_node.global_transform = gt
	card_node.rotation = Vector3.ZERO
	engine.connect_card_signals(card_node)
	if card_node.has_method("make_active"): card_node.make_active(card_node.card_data)
	card_node.is_on_battlefield = true
	if card_node.collision_shape: card_node.collision_shape.disabled = false
	tag_etb_animation(card_node, "graveyard" if from_gy else "zone")
	if enter_tapped and not card_node.is_tapped: card_node.toggle_tap()
	else: engine._apply_etb_tapped_replacement(card_node, 0)

	if MagicRules.is_planeswalker(card_node.card_data) and card_node.has_method("modify_named_counter"):
		var start_loy: int = str(MagicRules.get_card_attribute(card_node.card_data, "loyalty", "0")).to_int()
		if start_loy > 0:
			card_node.modify_named_counter("loyalty", start_loy)
	if is_land_card: engine.battlefield_lands.append(card_node)
	else: engine.battlefield_non_lands.append(card_node)
	if MagicRules.is_saga(card_node.card_data) and card_node.has_method("modify_named_counter"):
		card_node.modify_named_counter("lore", 1)
		if engine.has_method("_trigger_saga_chapters"):
			engine._trigger_saga_chapters(card_node, 1)
	if _get_eb(): _get_eb().notify_etb(card_node, "Graveyard")
	engine.check_and_queue_triggers("ETB", card_node)
	update_battlefield_positions(true)
	update_zone_counters()
	engine.run_state_based_actions()

func attach_card_to_creature(attachment: Node3D, target_creature: Node3D, pay_equip_cost: bool = false) -> void:
	if not attachment or not target_creature or attachment == target_creature: return

	var type_line := MagicRules.get_card_type_line(attachment.card_data).to_lower()
	if pay_equip_cost and "equipment" in type_line and attachment.is_on_battlefield:
		var equip_cost: String = engine.parse_equip_cost(attachment.card_data.get("oracle_text", ""))
		if not equip_cost.is_empty() and not engine.can_pay_and_drain_cost(equip_cost): return

	if attachment.get("attached_to") != null:
		detach_card(attachment, true)

	if attachment.has_meta("_attach_tween"):
		var old_tw: Variant = attachment.get_meta("_attach_tween")
		if old_tw is Tween and (old_tw as Tween).is_valid():
			(old_tw as Tween).kill()

	engine.battlefield_non_lands.erase(attachment); engine.active_stack.erase(attachment)
	if attachment in engine.hand_cards: engine.hand_cards.erase(attachment); update_hand_positions(true)

	attachment.attached_to = target_creature
	if not attachment in target_creature.attachments: target_creature.attachments.append(attachment)

	attachment.is_on_battlefield = true; attachment.is_tapped = false
	attachment.visible = true
	if attachment.collision_shape: attachment.collision_shape.disabled = false

	var host_parent: Node = target_creature.get_parent() if target_creature.get_parent() != null else engine
	if attachment.get_parent() != host_parent:
		var gt_att := attachment.global_transform
		attachment.reparent(host_parent, true)
		attachment.global_transform = gt_att

	engine.hud_manager.cancel_attachment_targeting()
	update_battlefield_positions(true)
	engine.run_state_based_actions()

func detach_card(attachment: Node3D, skip_layout: bool = false) -> void:
	if not attachment: return
	var host_creature: Node3D = attachment.get("attached_to")
	if host_creature and is_instance_valid(host_creature) and "attachments" in host_creature:
		host_creature.attachments.erase(attachment)
	attachment.attached_to = null

	var type_line := MagicRules.get_card_type_line(attachment.card_data).to_lower()
	if "aura" in type_line and not skip_layout:
		move_to_graveyard(attachment)
	elif not skip_layout:
		var global_trans := attachment.global_transform
		attachment.reparent(engine, true)
		attachment.global_transform = global_trans
		if not attachment in engine.battlefield_non_lands: engine.battlefield_non_lands.append(attachment)
		update_battlefield_positions(true)

func _handle_meld_leave_battlefield(card_node: Node3D, dest_method: String) -> bool:
	if card_node == null or not is_instance_valid(card_node) or not card_node.has_meta("meld_source_cards"):
		return false
	var srcs: Variant = card_node.get_meta("meld_source_cards")
	card_node.remove_meta("meld_source_cards")
	engine.battlefield_non_lands.erase(card_node)
	engine.battlefield_lands.erase(card_node)
	card_node.is_on_battlefield = false
	card_node.queue_free()
	if srcs is Array:
		for s in srcs:
			if s is Node3D and is_instance_valid(s):
				call(dest_method, s)
	return true

func _check_empty_library_win_replacement(pid: int) -> bool:
	for p in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		if engine.get_card_controller_id(p) != pid: continue
		var ol := OracleParser.get_active_oracle_text_for_permanent(p).to_lower()
		if "library has no cards" in ol and "win the game instead" in ol:
			if engine.has_method("declare_player_wins"):
				engine.declare_player_wins(pid, "%s wins from an empty library!" % engine.get_player_display_name(pid))
			return true
	return false
