class_name ManaSystem
extends RefCounted

var engine: Node = null
var recent_mana_taps: Array[Dictionary] = []

func setup(p_engine: Node) -> void:
	engine = p_engine

func _get_eb() -> Node:
	return engine.get_node_or_null("/root/EventBus") if (engine and engine.is_inside_tree()) else null

func get_commander_color_identity(pid: int) -> Array[String]:
	var ci_set := {}
	var all_c: Array = engine.command_zone_cards + engine.battlefield_non_lands + engine.battlefield_lands + engine.graveyard_stack + engine.exile_stack + engine.hand_cards + engine.library_stack
	if pid != engine.local_player_id:
		all_c = (engine.player_command_zones.get(pid, []) if "player_command_zones" in engine else []) + engine.battlefield_non_lands + engine.battlefield_lands + engine.player_graveyards.get(pid, []) + engine.player_exile.get(pid, []) + engine.player_hands.get(pid, []) + engine.player_libraries.get(pid, [])
	for c in all_c:
		if not is_instance_valid(c): continue
		if c.has_meta("is_commander") and bool(c.get_meta("is_commander")) and engine.get_card_owner_id(c) == pid:
			for ci in c.card_data.get("color_identity", []):
				ci_set[str(ci).to_upper()] = true
	var out: Array[String] = []
	for col_k in ["W", "U", "B", "R", "G"]:
		if ci_set.has(col_k): out.append(col_k)
	return out






func empty_mana_pool() -> void:
	for bk in engine.commander_mana_bonus_pool.keys():
		engine.commander_mana_bonus_pool[bk] = 0
	var keep_all_as_c := false
	var keep_cols: Array[String] = []
	for p in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if engine.get_card_controller_id(p) != engine.local_player_id: continue
		var ol := OracleParser.get_active_oracle_text_for_permanent(p).to_lower()
		if "don't lose unspent mana" in ol or "lose unspent mana" in ol or "doesn't empty" in ol or "unspent mana doesn't empty" in ol:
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
			total_u += int(engine.mana_pool.get(color, 0))
			engine.mana_pool[color] = 0
		engine.mana_pool["C"] = int(engine.mana_pool.get("C", 0)) + total_u
	else:
		for color in engine.mana_pool.keys():
			if not (color in keep_cols):
				engine.mana_pool[color] = 0
	engine.restricted_mana.clear()
	engine.event_ledger.log_event(GameEventLedger.EventType.MANA_EMPTIED, {})
	_get_eb().notify_mana(engine.mana_pool)


func get_taxed_mana_cost(card_node: Node3D) -> String:
	var base_cost: String = card_node.card_data.get("mana_cost", card_node.card_data.get("manaCost", ""))
	var casts: int = int(engine.commander_cast_counts.get(card_node, 0))
	return base_cost if casts == 0 else base_cost + "{2}".repeat(casts)

# --- STATE-BASED ACTIONS & TRIGGERS ---



func _clear_mana_preview() -> void:
	for c in engine._mana_preview_cards:
		if is_instance_valid(c) and c.has_method("set_highlight"):
			c.set_highlight(false)
	engine._mana_preview_cards.clear()


func _update_mana_preview_for_card(card: Node3D) -> void:
	_clear_mana_preview()
	if not is_instance_valid(card) or not engine.turn_manager: return
	if engine.turn_manager.priority_player_id != engine.local_player_id: return
	var is_castable_zone: bool = (card in engine.hand_cards) or (card in engine.command_zone_cards) or (card in engine.graveyard_stack) or (card in engine.exile_stack)
	if not is_castable_zone: return
	if MagicRules.is_land(card.card_data): return
	var raw_cost: String = str(MagicRules.get_card_attribute(card.card_data, "mana_cost", ""))
	if raw_cost.is_empty(): return
	var is_cmd: bool = (card in engine.command_zone_cards)
	var base_cost: String = get_taxed_mana_cost(card) if is_cmd else raw_cost
	var red := ContinuousEffectsEngine.get_cost_reduction(card.card_data, engine.local_player_id, engine.battlefield_lands, engine.battlefield_non_lands)
	var final_cost: String = ContinuousEffectsEngine.apply_cost_reduction(base_cost, red)
	var s_ctx := {"type_line": MagicRules.get_card_type_line(card.card_data), "is_commander": is_cmd, "is_activated": false, "is_multicolored": card.card_data.get("colors", []).size() > 1}
	var to_tap := preview_auto_tap_sources(final_cost, engine.local_player_id, s_ctx)
	for src_c in to_tap:
		if is_instance_valid(src_c) and src_c.has_method("set_highlight"):
			src_c.set_highlight(true)
			engine._mana_preview_cards.append(src_c)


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

	for b in engine.eot_mana_bonuses:
		if not bool(b.get("all_players", true)) and int(b.get("owner_id", 0)) != tapper_id:
			continue
		var flt := str(b.get("filter", "land")).to_lower()
		var flt_ok := (flt == "land" and is_land_card) or (flt in tl)
		if flt_ok:
			var ac := str(b.get("add_color", ""))
			extra.append(base_c if ac.is_empty() else ac)

	var mult := 1
	var sym_rx := MagicRules.rx("adds?(?:\\s+an\\s+additional)?\\s+\\{([WUBRGC])\\}")
	for perm in engine.battlefield_lands + engine.battlefield_non_lands:
		if not is_instance_valid(perm) or not perm.is_on_battlefield: continue
		var p_ctrl: int = engine.get_card_controller_id(perm)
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
	var owner_id: int = engine.get_card_owner_id(card_node)
	if life_cost > 0 and int(engine.player_life.get(owner_id, 0)) <= life_cost:
		return
	if not mana_cost.is_empty():
		var pay_ctx_m: Dictionary = {"is_activated": true}
		if tap_cost: pay_ctx_m["exclude_source"] = card_node
		if not can_pay_and_drain_cost(mana_cost, owner_id, pay_ctx_m):
			if owner_id == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("show_toast"):
				engine.hud_manager.show_toast("Not enough mana to pay %s!" % mana_cost, Color(1.0, 0.45, 0.30, 1.0))
			return
	if tap_cost and not card_node.is_tapped:
		card_node.toggle_tap()
		engine.event_ledger.log_event(GameEventLedger.EventType.CARD_TAPPED, {"card_name": card_node.card_data.get("name", "")})
	if life_cost > 0:
		engine.modify_life(owner_id, -life_cost)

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
				engine.mana_pool[c_s] += 1
			else:
				engine.restricted_mana.append({"color": c_s, "restriction": restriction, "chosen_type": chosen_type})
			spawned_cols.append(c_s)
	elif bool(ab.get("dynamic_each_color", false)):
		pass
	else:
		var c_pick := chosen_color if not chosen_color.is_empty() else (str(cols[0]) if not cols.is_empty() else "C")
		var track_cmd_bonus: bool = bool(ab.get("commander_etb_counters", false)) and owner_id == engine.local_player_id
		for _i in range(amt):
			if restriction.is_empty():
				engine.mana_pool[c_pick] += 1
				if track_cmd_bonus:
					engine.commander_mana_bonus_pool[c_pick] = int(engine.commander_mana_bonus_pool.get(c_pick, 0)) + 1
			else:
				engine.restricted_mana.append({"color": c_pick, "restriction": restriction, "chosen_type": chosen_type})
			spawned_cols.append(c_pick)

	if not spawned_cols.is_empty():
		var bonus_cols := get_bonus_mana_for_tap(card_node, spawned_cols, owner_id)
		for bc in bonus_cols:
			if restriction.is_empty():
				engine.mana_pool[bc] = int(engine.mana_pool.get(bc, 0)) + 1
			else:
				engine.restricted_mana.append({"color": bc, "restriction": restriction, "chosen_type": chosen_type})
			spawned_cols.append(bc)
		engine.spawn_mana_produced_animation(card_node, spawned_cols)
		if owner_id == engine.local_player_id and tap_cost and not sac_cost and is_instance_valid(card_node):
			recent_mana_taps.append({
				"card": card_node,
				"colors": spawned_cols.duplicate(),
				"restricted": not restriction.is_empty(),
				"life_paid": life_cost
			})
	if is_instance_valid(card_node):
		var m_ol := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "")).to_lower()
		for m_line in m_ol.split("\n"):
			if "when you next cast" in m_line and "copy that spell" in m_line:
				if not engine.delayed_spell_copy_triggers.has(owner_id):
					engine.delayed_spell_copy_triggers[owner_id] = []
				engine.delayed_spell_copy_triggers[owner_id].append({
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
			engine.zone_manager.move_to_graveyard(card_node)
	_get_eb().notify_mana(engine.mana_pool)


func get_max_available_x(mana_cost_str: String, payer_id: int = -1) -> int:
	if payer_id < 0: payer_id = engine.local_player_id
	var x_count := maxi(1, OracleParser.count_x_in_mana_cost(mana_cost_str))
	var non_x_cost := 0
	for result in engine.MANA_COST_REGEX.search_all(mana_cost_str):
		var sym: String = result.get_string(1).to_upper()
		if sym == "X": continue
		if sym.is_valid_int(): non_x_cost += sym.to_int()
		else: non_x_cost += 1
	var total_avail := 0
	if payer_id == engine.local_player_id:
		for c in engine.mana_pool.keys(): total_avail += int(engine.mana_pool[c])
	for card in engine.battlefield_lands + engine.battlefield_non_lands:
		if not is_instance_valid(card) or card.is_tapped: continue
		if engine.get_card_owner_id(card) != payer_id: continue
		var tl := MagicRules.get_card_type_line(card.card_data).to_lower()
		var has_haste: bool = card.has_method("has_keyword") and bool(card.has_keyword("haste"))
		if "creature" in tl and card.has_summoning_sickness and not has_haste: continue
		var o_up := str(MagicRules.get_card_attribute(card.card_data, "oracle_text", "")).to_upper()
		if "land" in tl or "{T}: ADD" in o_up or "ADD ONE MANA" in o_up:
			total_avail += 1
	return maxi(0, int(float(total_avail - non_x_cost) / float(x_count)))



func _collect_untapped_mana_sources(pid: int) -> Array:
	var out: Array = []
	for card in engine.battlefield_lands + engine.battlefield_non_lands:
		if not is_instance_valid(card) or not card.is_on_battlefield: continue
		if engine.get_card_controller_id(card) != pid or card.is_tapped: continue
		var tl := MagicRules.get_card_type_line(card.card_data).to_lower()
		var has_haste: bool = card.has_method("has_keyword") and bool(card.has_keyword("haste"))
		if "creature" in tl and card.has_summoning_sickness and not has_haste: continue
		var m_abs := OracleParser.parse_mana_abilities(card.card_data, card)
		if not m_abs.is_empty():
			out.append(m_abs)
	return out


func can_player_potentially_afford(mana_cost_str: String, pid: int = -1, spell_context: Dictionary = {}) -> bool:
	if pid < 0: pid = engine.local_player_id
	if mana_cost_str.is_empty() or mana_cost_str == "{}" or mana_cost_str == "0":
		return true
	var avail_total := 0
	var avail_colors := {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
	if pid == engine.local_player_id:
		for ck in engine.mana_pool.keys():
			var amt: int = int(engine.mana_pool[ck])
			avail_total += amt
			if avail_colors.has(ck): avail_colors[ck] += amt
		for rm in engine.restricted_mana:
			if not spell_context.is_empty() and not _does_mana_match_context(str(rm.get("restriction", "")), str(rm.get("chosen_type", "")), spell_context):
				continue
			avail_total += 1
			var rc: String = str(rm.get("color", "C"))
			if avail_colors.has(rc): avail_colors[rc] += 1
	var src_lists: Array = engine._cached_mana_sources if engine._cached_mana_sources_pid == pid else _collect_untapped_mana_sources(pid)
	for m_abs in src_lists:
		var best_amt := 0
		for ab in m_abs:
			var ab_cost: String = str(ab.get("mana_cost", ""))
			if not ab_cost.is_empty(): continue
			if not spell_context.is_empty() and not _does_mana_match_context(str(ab.get("restriction", "")), str(ab.get("chosen_type", "")), spell_context):
				continue
			var fc_arr: Array = ab.get("fixed_combo", [])
			if not fc_arr.is_empty():
				best_amt = maxi(best_amt, fc_arr.size())
				for fc in fc_arr:
					var fcs := str(fc).to_upper()
					if avail_colors.has(fcs): avail_colors[fcs] += 1
			elif bool(ab.get("dynamic_each_color", false)):
				pass
			else:
				best_amt = maxi(best_amt, maxi(1, int(ab.get("amount", 1))))
				for col in ab.get("colors", []):
					var cs := str(col).to_upper()
					if avail_colors.has(cs): avail_colors[cs] += 1
		avail_total += best_amt
	var req_total := 0
	var req_colors := {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
	for res in engine.MANA_COST_REGEX.search_all(mana_cost_str):
		var sym: String = res.get_string(1).to_upper()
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


func _solve_mana_payment(mana_cost_str: String, payer_id: int = -1, spell_context: Dictionary = {}) -> Dictionary:
	if payer_id < 0: payer_id = engine.local_player_id
	if mana_cost_str.is_empty() or mana_cost_str == "{}" or mana_cost_str == "0":
		return {"can_pay": true, "cards_to_tap": [], "tapped_card_colors": {}, "generated_mana_to_add": {}, "used_restricted_indices": [], "life_cost": 0, "e_need": 0, "colored_required": {}, "hybrid_requirements": [], "remaining_generic": 0}
	var e_need: int = mana_cost_str.to_upper().count("{E}")
	if e_need > 0:
		var cur_e: int = int(engine.player_counters.get(payer_id, {}).get("energy", 0))
		if cur_e < e_need: return {"can_pay": false}
		mana_cost_str = mana_cost_str.replace("{E}", "").replace("{e}", "")
		if mana_cost_str.strip_edges().is_empty():
			return {"can_pay": true, "cards_to_tap": [], "tapped_card_colors": {}, "generated_mana_to_add": {}, "used_restricted_indices": [], "life_cost": 0, "e_need": e_need, "colored_required": {}, "hybrid_requirements": [], "remaining_generic": 0}

	var colored_required := {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
	var generic_required := 0
	var hybrid_requirements := []

	for result in engine.MANA_COST_REGEX.search_all(mana_cost_str):
		var symbol: String = result.get_string(1).to_upper()
		if symbol.is_valid_int():
			generic_required += symbol.to_int()
		elif "/" in symbol:
			var options := []
			var parts: PackedStringArray = symbol.split("/")
			var is_phy: bool = "P" in parts
			for part in parts:
				part = part.strip_edges()
				if part.is_valid_int(): generic_required += part.to_int()
				elif part in colored_required: options.append(part)
			if is_phy: options.append("P")
			if not options.is_empty(): hybrid_requirements.append(options)
		elif symbol in colored_required:
			colored_required[symbol] += 1

	var active_pool: Dictionary = engine.mana_pool if payer_id == engine.local_player_id else {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
	var temp_pool := active_pool.duplicate()
	var used_restricted_indices: Array[int] = []

	# First try matching restricted mana in pool for colored/colorless requirements
	var missing_colored := colored_required.duplicate()
	if payer_id == engine.local_player_id:
		for ri in range(engine.restricted_mana.size()):
			var rm: Dictionary = engine.restricted_mana[ri]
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
		if payer_id == engine.local_player_id:
			for ri in range(engine.restricted_mana.size()):
				if ri in used_restricted_indices: continue
				var rm: Dictionary = engine.restricted_mana[ri]
				if not _does_mana_match_context(str(rm.get("restriction", "")), str(rm.get("chosen_type", "")), spell_context): continue
				if str(rm.get("color", "")) in options:
					used_restricted_indices.append(ri); paid = true; break
		if not paid:
			for opt in options:
				if opt != "P" and int(temp_pool.get(opt, 0)) > 0:
					temp_pool[opt] -= 1; paid = true; break
		if not paid: missing_hybrid.append(options)

	var remaining_generic := generic_required
	if payer_id == engine.local_player_id:
		for ri in range(engine.restricted_mana.size()):
			if remaining_generic <= 0: break
			if ri in used_restricted_indices: continue
			var rm: Dictionary = engine.restricted_mana[ri]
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
		var cur_life: int = int(engine.player_life.get(payer_id, 40))
		for card in engine.battlefield_lands + engine.battlefield_non_lands:
			if not is_instance_valid(card) or card.is_tapped: continue
			if spell_context.get("exclude_source", null) == card: continue
			if engine.get_card_controller_id(card) != payer_id: continue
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
				if int(engine.player_life.get(payer_id, 0)) - int(life_cost_state["total"]) > 2:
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


func preview_auto_tap_sources(mana_cost_str: String, payer_id: int = -1, spell_context: Dictionary = {}) -> Array[Node3D]:
	if payer_id < 0: payer_id = engine.local_player_id
	var res := _solve_mana_payment(mana_cost_str, payer_id, spell_context)
	if not bool(res.get("can_pay", false)):
		return []
	var out: Array[Node3D] = []
	for c in res.get("cards_to_tap", []):
		if c is Node3D and is_instance_valid(c):
			out.append(c)
	return out


func can_pay_and_drain_cost(mana_cost_str: String, payer_id: int = -1, spell_context: Dictionary = {}) -> bool:
	if payer_id < 0: payer_id = engine.local_player_id
	var res := _solve_mana_payment(mana_cost_str, payer_id, spell_context)
	if not bool(res.get("can_pay", false)): return false
	engine.last_mana_colors_spent.clear()
	engine.last_phyrexian_life_paid = 0
	engine.last_mana_spent_amount = 0
	var e_need: int = int(res.get("e_need", 0))
	if e_need > 0:
		engine.modify_player_counter(payer_id, "energy", -e_need)
	var active_pool: Dictionary = engine.mana_pool if payer_id == engine.local_player_id else {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
	var used_restricted_indices: Array = res.get("used_restricted_indices", [])
	if payer_id == engine.local_player_id and not used_restricted_indices.is_empty():
		used_restricted_indices.sort()
		used_restricted_indices.reverse()
		for ri in used_restricted_indices:
			if int(ri) >= 0 and int(ri) < engine.restricted_mana.size():
				engine.restricted_mana.remove_at(int(ri))

	var cards_to_tap: Array = res.get("cards_to_tap", [])
	var tapped_card_colors: Dictionary = res.get("tapped_card_colors", {})
	var generated_mana_to_add: Dictionary = res.get("generated_mana_to_add", {})
	for card in cards_to_tap:
		if card is Node3D and is_instance_valid(card):
			card.toggle_tap()
			if tapped_card_colors.has(card): engine.spawn_mana_produced_animation(card, tapped_card_colors[card])
	var life_cost: int = int(res.get("life_cost", 0))
	if life_cost > 0:
		engine.modify_life(payer_id, -life_cost)
	for color in generated_mana_to_add.keys(): active_pool[color] += generated_mana_to_add[color]
	if not cards_to_tap.is_empty(): engine.zone_manager.update_battlefield_positions(true)

	var colored_required: Dictionary = res.get("colored_required", {})
	var hybrid_requirements: Array = res.get("hybrid_requirements", [])
	var remaining_to_pay: int = int(res.get("remaining_generic", 0))
	for color in colored_required:
		var need: int = mini(int(colored_required[color]), int(active_pool[color]))
		active_pool[color] -= need
		if need > 0 and color in ["W", "U", "B", "R", "G"] and not (color in engine.last_mana_colors_spent):
			engine.last_mana_colors_spent.append(color)
	for options in hybrid_requirements:
		var drained_h := false
		for opt in options:
			if opt != "P" and int(active_pool.get(opt, 0)) > 0:
				active_pool[opt] -= 1; drained_h = true
				if opt in ["W", "U", "B", "R", "G"] and not (opt in engine.last_mana_colors_spent):
					engine.last_mana_colors_spent.append(opt)
				break
		if not drained_h and ("P" in options):
			engine.modify_life(payer_id, -2)
			engine.last_phyrexian_life_paid += 2
	for color in ["C", "W", "U", "B", "R", "G"]:
		while remaining_to_pay > 0 and active_pool[color] > 0:
			active_pool[color] -= 1; remaining_to_pay -= 1
			if color in ["W", "U", "B", "R", "G"] and not (color in engine.last_mana_colors_spent):
				engine.last_mana_colors_spent.append(color)

	for col_k_amt in res.get("colored_required", {}).keys():
		engine.last_mana_spent_amount += int(res.get("colored_required", {})[col_k_amt])
	engine.last_mana_spent_amount += (res.get("hybrid_requirements", []) as Array).size() + int(res.get("remaining_generic", 0))
	if payer_id == engine.local_player_id:
		_clear_mana_preview()
		_get_eb().notify_mana(engine.mana_pool)
	return true


func _can_pay_ward_cost(w_cost: String, payer_id: int) -> bool:
	var wl := w_cost.to_lower().strip_edges()
	if "pay " in wl and "life" in wl:
		var l_amt := AbilityResolver._extract_number(wl, "pay ")
		if int(engine.player_life.get(payer_id, 0)) <= l_amt: return false
		engine.modify_life(payer_id, -l_amt)
		return true
	if "discard" in wl:
		var h_arr: Array = engine.hand_cards if payer_id == engine.local_player_id else engine.player_hands.get(payer_id, [])
		if h_arr.is_empty(): return false
		var dc: Node3D = h_arr.pop_back()
		if payer_id == engine.local_player_id: engine.zone_manager.update_hand_positions(true)
		else: engine.zone_manager.update_opponent_hand_positions(payer_id, true)
		engine._on_card_to_graveyard(dc)
		return true
	if "sacrifice" in wl:
		for p in engine.battlefield_non_lands + engine.battlefield_lands:
			if is_instance_valid(p) and engine.get_card_owner_id(p) == payer_id:
				if "creature" in wl and not MagicRules.is_creature(p.card_data, 0, p): continue
				engine._on_card_to_graveyard(p)
				return true
		return false
	return can_pay_and_drain_cost(w_cost, payer_id)




func clear_recent_mana_taps() -> void:
	recent_mana_taps.clear()

func undo_recent_mana_taps() -> int:
	if recent_mana_taps.is_empty(): return 0
	var undone := 0
	for i in range(recent_mana_taps.size() - 1, -1, -1):
		var entry: Dictionary = recent_mana_taps[i]
		var c_node: Variant = entry.get("card", null)
		if c_node is Node3D and is_instance_valid(c_node) and bool(c_node.get("is_on_battlefield")) and bool(c_node.get("is_tapped")):
			if c_node.has_method("toggle_tap"):
				c_node.toggle_tap()
			var cols_arr: Array = entry.get("colors", [])
			if not bool(entry.get("restricted", false)):
				for col_s in cols_arr:
					var ck := str(col_s)
					engine.mana_pool[ck] = maxi(0, int(engine.mana_pool.get(ck, 0)) - 1)
			else:
				for _ri in range(cols_arr.size()):
					if not engine.restricted_mana.is_empty():
						engine.restricted_mana.pop_back()
			var lp: int = int(entry.get("life_paid", 0))
			if lp > 0 and engine.has_method("modify_life"):
				engine.modify_life(engine.local_player_id, lp)
			undone += 1
	recent_mana_taps.clear()
	if undone > 0:
		if engine.has_method("refresh_playable_card_glows"): engine.refresh_playable_card_glows()
		if engine.hud_manager and engine.hud_manager.has_method("update_hud"): engine.hud_manager.update_hud()
	return undone
