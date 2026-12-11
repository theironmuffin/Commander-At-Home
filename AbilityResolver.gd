class_name AbilityResolver
extends RefCounted

static func _get_event_bus(engine: Node) -> Node:
	if engine and is_instance_valid(engine) and engine.is_inside_tree():
		return engine.get_node_or_null("/root/EventBus")
	return null

static func _emit_damage(engine: Node, src: Variant, tgt: Variant, amt: int) -> void:
	var eb := _get_event_bus(engine)
	if eb: eb.damage_dealt.emit(src, tgt, amt)

static func _play_sfx(engine: Node, sfx_name: String) -> void:
	var eb := _get_event_bus(engine)
	if eb: eb.play_sfx(sfx_name)

static func _notify_stack(engine: Node, sz: int) -> void:
	var eb := _get_event_bus(engine)
	if eb: eb.notify_stack(sz)


static var _REMINDER_REGEX: RegEx
static var _PT_REGEX: RegEx
static var _TOKEN_PT_REGEX: RegEx
static var _MANA_SYM_REGEX: RegEx
static var _ANY_COUNTER_REGEX: RegEx

static func _ensure_regex() -> void:
	if _REMINDER_REGEX == null:
		_REMINDER_REGEX = RegEx.new()
		_REMINDER_REGEX.compile("\\([^)]*\\)")
	if _PT_REGEX == null:
		_PT_REGEX = RegEx.new()
		_PT_REGEX.compile("([+-]\\d+)/([+-]\\d+)")
	if _TOKEN_PT_REGEX == null:
		_TOKEN_PT_REGEX = RegEx.new()
		_TOKEN_PT_REGEX.compile("(\\d+|x)/(\\d+|x)\\s+([a-zA-Z\\s]+?)\\s+creature token")
	if _MANA_SYM_REGEX == null:
		_MANA_SYM_REGEX = RegEx.new()
		_MANA_SYM_REGEX.compile("\\{([WUBRGC])\\}")
	if _ANY_COUNTER_REGEX == null:
		_ANY_COUNTER_REGEX = RegEx.new()
		_ANY_COUNTER_REGEX.compile("([+-]?\\d+/[+-]?\\d+|first strike|double strike|[a-z][a-z\\-]+)\\s+counter")

# Evaluate conditional MTG phrases ("you control a Forest or an Island", "you control two or more other lands", etc.)
static func evaluate_condition(cond_raw: String, source: Node3D, engine: Node, owner_id: int) -> bool:
	var cl_w := cond_raw.strip_edges().to_lower()
	if "no spells were cast last turn" in cl_w and engine != null and "last_turn_spells_cast" in engine:
		return int(engine.last_turn_spells_cast) == 0
	if ("two or more spells" in cl_w and "last turn" in cl_w) and engine != null and "last_turn_max_player_spells" in engine:
		return int(engine.last_turn_max_player_spells) >= 2
	if not engine: return false
	var cond := cond_raw.to_lower().strip_edges().trim_suffix(".")
	if cond.is_empty(): return true

	if cond in ["it's your turn", "it is your turn", "its your turn"]:
		return engine.turn_manager != null and int(engine.turn_manager.active_player_id) == owner_id
	if cond in ["it's not your turn", "it is not your turn", "its not your turn"]:
		return engine.turn_manager != null and int(engine.turn_manager.active_player_id) != owner_id

	var all_perms: Array = engine.battlefield_lands + engine.battlefield_non_lands

	# 0. "you control [another] creature with power/toughness N or greater/less"
	var pow_rx := MagicRules.rx("(?:(other|another)\\s+)?creature\\s+with\\s+(power|toughness)\\s+(\\d+)\\s+or\\s+(greater|less)")
	var pow_m := pow_rx.search(cond)
	if pow_m:
		var has_other_p: bool = not pow_m.get_string(1).is_empty()
		var stat_k: String = pow_m.get_string(2)
		var req_val: int = pow_m.get_string(3).to_int()
		var is_gt: bool = (pow_m.get_string(4) == "greater")
		for p in all_perms:
			if not is_instance_valid(p) or not p.is_on_battlefield: continue
			if has_other_p and p == source: continue
			if engine.get_card_controller_id(p) != owner_id: continue
			if not MagicRules.is_creature(p.card_data, 0, p): continue
			var v_stat: int = int(p.dynamic_power) if stat_k == "power" else int(p.dynamic_toughness)
			if (is_gt and v_stat >= req_val) or (not is_gt and v_stat <= req_val):
				return true
		return false

	# 1. "you control [N] or more/fewer [other] [basic|nonbasic|nonland] <type>" (Prairie Stream, Fastlands, Gingerbread Cabin, etc.)
	if (" or more " in cond or " or fewer " in cond) and not ("life" in cond) and not ("opponents" in cond) and not ("counter" in cond) and not ("graveyard" in cond) and not ("hand" in cond) and not ("devotion" in cond):
		var oth_rx := MagicRules.rx("([a-z0-9]+)\\s+or\\s+(more|fewer)\\s+(?:(other)\\s+)?(?:(basic|nonbasic|nonland)\\s+)?([a-z]+)")
		var oth_m := oth_rx.search(cond)
		if oth_m:
			var req_oth := maxi(1, _extract_number("x " + oth_m.get_string(1), "x "))
			var cmp_mode := oth_m.get_string(2)
			var has_other := not oth_m.get_string(3).is_empty()
			var qual := oth_m.get_string(4).strip_edges().to_lower()
			var raw_sub := oth_m.get_string(5).strip_edges().to_lower()
			if raw_sub.ends_with("s") and not raw_sub.ends_with("ss"):
				raw_sub = raw_sub.substr(0, raw_sub.length() - 1)
			var other_cnt := 0
			for p in all_perms:
				if not is_instance_valid(p) or not p.is_on_battlefield: continue
				if has_other and p == source: continue
				if engine.get_card_controller_id(p) != owner_id: continue
				var p_tl := MagicRules.get_effective_type_line(p.card_data, 0, p).to_lower()
				if qual == "basic" and not ("basic" in p_tl): continue
				if qual == "nonbasic" and ("basic" in p_tl): continue
				if qual == "nonland" and MagicRules.is_land(p.card_data): continue
				if raw_sub == "permanent" or (raw_sub == "land" and MagicRules.is_land(p.card_data)) or (raw_sub == "creature" and MagicRules.is_creature(p.card_data, 0, p)) or (raw_sub in p_tl):
					other_cnt += 1
			return (other_cnt >= req_oth) if cmp_mode == "more" else (other_cnt <= req_oth)

	# 2. "you have two or more opponents" (Battlebond / Crowdlands)
	if "two or more opponents" in cond:
		var living_opps := 0
		for pid in [1, 2, 3, 4]:
			if pid != owner_id and int(engine.player_life.get(pid, 0)) > 0:
				living_opps += 1
		return living_opps >= 2

	# 3. "you control a [Type/Subtype] or [Type/Subtype]" / "you control your commander"
	if "you control " in cond:
		if "commander" in cond:
			for p in all_perms:
				if not is_instance_valid(p) or not p.is_on_battlefield: continue
				if engine.get_card_controller_id(p) != owner_id: continue
				if p.has_meta("is_commander") and bool(p.get_meta("is_commander")):
					return true
			return false
		var req_part := cond.substr(cond.find("you control ") + 12).strip_edges()
		var options := req_part.split(" or ")
		for opt in options:
			var clean_opt := opt.strip_edges()
			var excl_self := ("another " in clean_opt) or ("other " in clean_opt)
			for prefix in ["a ", "an ", "another ", "other "]:
				if clean_opt.begins_with(prefix):
					clean_opt = clean_opt.substr(prefix.length()).strip_edges()
			if clean_opt.is_empty(): continue
			for p in all_perms:
				if not is_instance_valid(p) or not p.is_on_battlefield: continue
				if excl_self and p == source: continue
				if engine.get_card_controller_id(p) != owner_id: continue
				var t_line := MagicRules.get_effective_type_line(p.card_data, 0, p).to_lower()
				if clean_opt in t_line:
					return true
		return false

	# 4. Life checks ("you have [N] or more/less life", "an opponent has [N] or less/more life")
	if "life" in cond:
		if "opponent has " in cond:
			var opp_amt := _extract_number(cond, "opponent has ")
			var opp_less := ("or less" in cond or "or fewer" in cond)
			for pid in [1, 2, 3, 4]:
				if pid == owner_id: continue
				var pl := int(engine.player_life.get(pid, 0))
				if pl <= 0 and not opp_less: continue
				if (opp_less and pl <= opp_amt) or (not opp_less and pl >= opp_amt):
					return true
			return false
		if "you have " in cond:
			var amt := _extract_number(cond, "you have ")
			var is_less := ("or less" in cond or "or fewer" in cond)
			var my_life := int(engine.player_life.get(owner_id, 0))
			return (my_life <= amt) if is_less else (my_life >= amt)

	# 4b. "this artifact/creature/permanent is untapped/tapped" (Howling Mine, Trinisphere, Sokrates, etc.)
	if "is untapped" in cond and source != null and is_instance_valid(source):
		return not bool(source.is_tapped)
	if "is tapped" in cond and source != null and is_instance_valid(source):
		return bool(source.is_tapped)

	# 4c. Devotion checks ("your devotion to <color> is <N> or more / less than <N>")
	if "devotion to " in cond:
		var dev_cols := MagicRules.parse_devotion_colors(cond)
		var cur_dev := MagicRules.get_devotion(owner_id, dev_cols, engine)
		var lt_m := MagicRules.rx("less than ([a-z0-9]+)").search(cond)
		if lt_m:
			var req_lt := maxi(1, _extract_number("x " + lt_m.get_string(1), "x "))
			return cur_dev < req_lt
		var ge_m := MagicRules.rx("([a-z0-9]+) or more").search(cond)
		if ge_m:
			var req_ge := maxi(1, _extract_number("x " + ge_m.get_string(1), "x "))
			return cur_dev >= req_ge

	# 5. Linked-exile card type checks ("it's a land card", "it's a nonland card", etc.)
	if cond.begins_with("it's ") or cond.begins_with("it is "):
		var last_ex: Dictionary = engine.get_meta("last_linked_exile_card") if engine.has_meta("last_linked_exile_card") else {}
		if last_ex.is_empty():
			return false
		if "nonland" in cond:
			return not MagicRules.is_land(last_ex)
		if "land" in cond:
			return MagicRules.is_land(last_ex)
		var tl := MagicRules.get_card_type_line(last_ex).to_lower()
		for ctype in ["creature", "artifact", "enchantment", "planeswalker", "instant", "sorcery", "battle"]:
			if ctype in cond:
				return ctype in tl
		return false

	# 5b. Permanent counter checks ("has N or more <type> counters on it", "has a <type> counter on it", "has no counters on it")
	if "counter" in cond and ("on it" in cond or "on this" in cond) and source != null and is_instance_valid(source):
		var ctr_rx := MagicRules.rx("(?:has|there are)\\s+(?:at least\\s+)?([a-z0-9]+)\\s+or\\s+more\\s+([a-z0-9\\+\\-/]+)\\s+counters?")
		var ctr_m := ctr_rx.search(cond)
		if ctr_m:
			var req_cn := maxi(1, _extract_number("x " + ctr_m.get_string(1), "x "))
			var c_kind := ctr_m.get_string(2).strip_edges().to_lower()
			var cur_cn := 0
			if (c_kind == "+1/+1" or c_kind == "-1/-1") and "counter_amount" in source:
				cur_cn = int(source.counter_amount) if c_kind == "+1/+1" else -int(source.counter_amount)
			elif source.has_method("get_named_counter"):
				cur_cn = source.get_named_counter(c_kind)
			return cur_cn >= req_cn
		var one_rx := MagicRules.rx("(?:has|there is|there are)\\s+(a|an|no|at least one)\\s+(?:([a-z0-9\\+\\-/]+)\\s+)?counters?")
		var one_m := one_rx.search(cond)
		if one_m:
			var quant := one_m.get_string(1).strip_edges().to_lower()
			var c_kind2 := one_m.get_string(2).strip_edges().to_lower()
			var cur_cn2 := 0
			if c_kind2.is_empty():
				if "counter_amount" in source:
					cur_cn2 += absi(int(source.counter_amount))
				if "named_counters" in source and source.named_counters is Dictionary:
					for k_nc in source.named_counters.keys():
						cur_cn2 += maxi(0, int(source.named_counters[k_nc]))
			elif (c_kind2 == "+1/+1" or c_kind2 == "-1/-1") and "counter_amount" in source:
				cur_cn2 = int(source.counter_amount) if c_kind2 == "+1/+1" else -int(source.counter_amount)
			elif source.has_method("get_named_counter"):
				cur_cn2 = source.get_named_counter(c_kind2)
			return (cur_cn2 == 0) if quant == "no" else (cur_cn2 >= 1)

	# 6. Graveyard threshold & Delirium ("N or more cards [are] in your graveyard", "four or more card types among cards in your graveyard")
	if "in your graveyard" in cond and " or more " in cond:
		var gy_arr: Array = engine.graveyard_stack if owner_id == engine.local_player_id else engine.player_graveyards.get(owner_id, [])
		if "card types among cards in your graveyard" in cond:
			var del_m := MagicRules.rx("([a-z0-9]+)\\s+or\\s+more\\s+card\\s+types").search(cond)
			var req_types := maxi(1, _extract_number("x " + del_m.get_string(1), "x ")) if del_m else 4
			var seen_types: Dictionary = {}
			for gc in gy_arr:
				if not is_instance_valid(gc): continue
				var tl_d := MagicRules.get_card_type_line(gc.card_data).to_lower()
				for ct_d in ["artifact", "battle", "creature", "enchantment", "instant", "kindred", "land", "planeswalker", "sorcery"]:
					if ct_d in tl_d:
						seen_types[ct_d] = true
			return seen_types.size() >= req_types
		var gy_rx := MagicRules.rx("(?:there are\\s+)?([a-z0-9]+)\\s+or\\s+more\\s+(?:([a-z0-9\\s]+?)\\s+)?cards?\\s+(?:are\\s+)?in\\s+your\\s+graveyard")
		var gy_m := gy_rx.search(cond)
		if gy_m:
			var req_n := maxi(1, _extract_number("x " + gy_m.get_string(1), "x "))
			var type_filter := gy_m.get_string(2).strip_edges().to_lower()
			var match_cnt := 0
			for gc in gy_arr:
				if not is_instance_valid(gc): continue
				if type_filter.is_empty():
					match_cnt += 1
				else:
					var tl := MagicRules.get_card_type_line(gc.card_data).to_lower()
					for tf_opt in type_filter.split(" or "):
						var tf_clean := tf_opt.strip_edges()
						if not tf_clean.is_empty() and tf_clean in tl:
							match_cnt += 1
							break
			return match_cnt >= req_n

	return false

# Entry point for spells, activated abilities, and triggered abilities
static func execute_effect_text(effect_text: String, source_card: Variant = null, target_node: Variant = null, engine_main: Node = null, controller_id_override: int = -1) -> void:
	if effect_text.is_empty():
		return
	_ensure_regex()

	var valid_source: Node3D = source_card if (source_card is Node3D and is_instance_valid(source_card)) else null
	var valid_target: Variant = target_node
	if target_node is Object and not is_instance_valid(target_node):
		valid_target = null

	var owner_id: int = controller_id_override if controller_id_override > 0 else (engine_main.get_card_owner_id(valid_source) if (engine_main and valid_source) else 1)
	if engine_main:
		engine_main.set_meta("last_linked_exile_card", {})
		engine_main.set_meta("exiled_controllers_this_spell", [])
		if valid_target is Node3D and is_instance_valid(valid_target):
			engine_main.set_meta("last_target_controller_id", engine_main.get_card_controller_id(valid_target))
		else:
			engine_main.set_meta("last_target_controller_id", -1)
		engine_main.set_meta("spell_chosen_creature_type", "")

	var cleaned := _REMINDER_REGEX.sub(effect_text, "", true).strip_edges()
	var was_kicked: bool = valid_source != null and valid_source.has_meta("was_kicked") and bool(valid_source.get_meta("was_kicked"))
	var was_bargained: bool = valid_source != null and valid_source.has_meta("was_bargained") and bool(valid_source.get_meta("was_bargained"))
	var cond_lines: Array[String] = []
	for raw_l in cleaned.split("\n"):
		var low_l := raw_l.strip_edges().to_lower()
		if low_l.begins_with("if this spell was kicked, ") or low_l.begins_with("if it was kicked, "):
			if was_kicked:
				var c_pos := raw_l.find(",")
				cond_lines.append(raw_l.substr(c_pos + 1).strip_edges())
			continue
		if low_l.begins_with("if this spell was bargained, ") or low_l.begins_with("if it was bargained, "):
			if was_bargained:
				var c_pos2 := raw_l.find(",")
				cond_lines.append(raw_l.substr(c_pos2 + 1).strip_edges())
			continue
		var c_if_p := low_l.find(",")
		if low_l.begins_with("if ") and c_if_p > 3 and valid_source != null:
			var if_cond_s := low_l.substr(3, c_if_p - 3).strip_edges()
			if "is tapped" in if_cond_s and not ("is untapped" in if_cond_s):
				if not bool(valid_source.is_tapped):
					continue
				cond_lines.append(raw_l.substr(c_if_p + 1).strip_edges())
				continue
			elif "is untapped" in if_cond_s:
				if bool(valid_source.is_tapped):
					continue
				cond_lines.append(raw_l.substr(c_if_p + 1).strip_edges())
				continue
		cond_lines.append(raw_l)
	cleaned = "\n".join(cond_lines)
	var cl_low := cleaned.to_lower()
	if "exile the top " in cl_low and "at the beginning of the next end step" in cl_low and ("remain exiled" in cl_low or "eldrazi spawn" in cl_low):
		var ex_amt := _extract_number(cl_low, "exile the top ")
		var exiled_cards := _handle_impulse_exile_cards(ex_amt, engine_main, owner_id)
		if engine_main and engine_main.turn_manager:
			engine_main.turn_manager.delayed_triggers.append({
				"phase": TurnManager.TurnPhase.END,
				"owner_id": owner_id,
				"callback": func():
					if not is_instance_valid(engine_main): return
					var ex_arr: Array = engine_main.exile_stack if owner_id == engine_main.local_player_id else engine_main.player_exile.get(owner_id, [])
					var gy_cnt := 0
					for ec in exiled_cards:
						if is_instance_valid(ec) and (ec in ex_arr):
							ex_arr.erase(ec)
							if ec.has_meta("playable_from_exile"): ec.remove_meta("playable_from_exile")
							if ec.has_meta("playable_by_pid"): ec.remove_meta("playable_by_pid")
							engine_main._on_card_to_graveyard(ec)
							gy_cnt += 1
					if gy_cnt > 0 and engine_main.has_method("_spawn_new_token"):
						var spawn_data := {
							"name": "Eldrazi Spawn",
							"type_line": "Token Creature — Eldrazi Spawn",
							"mana_cost": "",
							"cmc": 0,
							"colors": [],
							"power": "0",
							"toughness": "1",
							"oracle_text": "Sacrifice this creature: Add {C}."
						}
						for _si in range(gy_cnt):
							engine_main._spawn_new_token(spawn_data, 1, owner_id)
					if engine_main.zone_manager:
						engine_main.zone_manager.update_zone_counters()
			})
		return
	if engine_main:
		if valid_target is Node3D and is_instance_valid(valid_target):
			engine_main.set_meta("last_target_controller_id", engine_main.get_card_controller_id(valid_target))
		else:
			engine_main.set_meta("last_target_controller_id", -1)
	if ("the same is true for" in cl_low or "if a creature you control has " in cl_low) and ("gain " in cl_low or "gains " in cl_low) and engine_main:
		var my_creats: Array[Node3D] = []
		for bp in engine_main.battlefield_non_lands + engine_main.battlefield_lands:
			if is_instance_valid(bp) and bp.is_on_battlefield and engine_main.get_card_controller_id(bp) == owner_id and MagicRules.is_creature(bp.card_data, 0, bp):
				my_creats.append(bp)
		var cand_kws: Array[String] = []
		for kw in ContinuousEffectsEngine.GRANTABLE_KEYWORDS:
			if kw in cl_low:
				cand_kws.append(kw)
		if "landwalk" in cl_low:
			for lw in ["plainswalk", "islandwalk", "swampwalk", "mountainwalk", "forestwalk", "nonbasic landwalk", "artifact landwalk", "legendary landwalk"]:
				if not (lw in cand_kws): cand_kws.append(lw)
		var shared_kws: Array[String] = []
		for kw in cand_kws:
			for mc in my_creats:
				if mc.has_method("has_keyword") and bool(mc.has_keyword(kw)):
					shared_kws.append(kw)
					break
		if not shared_kws.is_empty():
			for mc in my_creats:
				var cur_tk: Array = mc.get_meta("temp_granted_keywords") if mc.has_meta("temp_granted_keywords") else []
				for skw in shared_kws:
					if not (skw in cur_tk): cur_tk.append(skw)
				mc.set_meta("temp_granted_keywords", cur_tk)
			if engine_main.has_method("run_state_based_actions"):
				engine_main.run_state_based_actions()
		return

	var clauses := _split_clauses(cleaned)

	_run_clause_chain(clauses, 0, valid_source, valid_target, engine_main, owner_id, true)

static func _run_clause_chain(clauses: Array[String], idx: int, source: Node3D, target: Variant, engine: Node, owner_id: int, last_succeeded: bool) -> void:
	if idx >= clauses.size():
		if engine and engine.has_method("run_state_based_actions"):
			engine.run_state_based_actions()
		return
	var c := clauses[idx].strip_edges()
	var c_lower := c.to_lower()
	var next_skip := 0
	if idx + 1 < clauses.size():
		var nx_l := clauses[idx + 1].to_lower().strip_edges().trim_suffix(".")
		if nx_l in ["it can't be regenerated", "they can't be regenerated", "it cannot be regenerated", "they cannot be regenerated"]:
			c += " (can't be regenerated)"
			c_lower = c.to_lower()
			next_skip = 1
	if c_lower.trim_suffix(".") in ["it can't be regenerated", "they can't be regenerated", "it cannot be regenerated", "they cannot be regenerated"]:
		_run_clause_chain(clauses, idx + 1, source, target, engine, owner_id, last_succeeded)
		return
	var clause_target: Variant = target
	if target is Array and (target as Array).size() >= 2:
		var t_arr: Array = target as Array
		var is_dual_dmg := ("fights " in c_lower or " fight " in c_lower or "that creature deals" in c_lower or "it deals" in c_lower or "deals damage equal to its power" in c_lower or "divided as you choose" in c_lower or "distribute " in c_lower or (source != null and is_instance_valid(source) and source.has_meta("target_divisions")))
		if not is_dual_dmg:
			if "you don't control" in c_lower or "an opponent controls" in c_lower or "opponent controls" in c_lower:
				clause_target = t_arr[1]
			else:
				clause_target = t_arr[0]

	if "choose a creature type" in c_lower and engine:
		var types: Array[String] = engine._collect_deck_creature_types(owner_id) if engine.has_method("_collect_deck_creature_types") else ["Human", "Elf", "Goblin", "Wizard", "Dragon"]
		for bp in engine.battlefield_non_lands:
			if is_instance_valid(bp) and MagicRules.is_creature(bp.card_data, 0, bp):
				var b_tl := MagicRules.get_card_type_line(bp.card_data)
				if "—" in b_tl:
					for st_w in b_tl.split("—")[1].strip_edges().split(" "):
						var cw := st_w.strip_edges()
						if not cw.is_empty() and not (cw in types): types.append(cw)
		if owner_id == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_etb_creature_type_popup"):
			var dummy_card := source if source != null else Node3D.new()
			engine.hud_manager.open_etb_creature_type_popup(dummy_card, types, func(chosen_t: String):
				engine.set_meta("spell_chosen_creature_type", chosen_t)
				_run_clause_chain(clauses, idx + 1, source, target, engine, owner_id, true)
			)
			return
		else:
			engine.set_meta("spell_chosen_creature_type", types[0] if not types.is_empty() else "Human")
			_run_clause_chain(clauses, idx + 1, source, target, engine, owner_id, true)
			return

	# Handle leading "If <condition>, <effect>" / "When you do, <effect>"
	if (c_lower.begins_with("if ") or c_lower.begins_with("when you do,")) and "," in c:
		var comma_idx := c.find(",")
		var prefix_len := 5 if c_lower.begins_with("when ") else 3
		var cond_str := c.substr(prefix_len, comma_idx - prefix_len).strip_edges().to_lower()
		var inner_eff := c.substr(comma_idx + 1).strip_edges()
		var cond_ok := false
		if cond_str == "you do" or cond_str == "you did" or cond_str == "you win the flip" or cond_str == "it comes up heads" or cond_str.begins_with("you discard") or cond_str.begins_with("a card is discarded"):
			cond_ok = last_succeeded
		elif cond_str == "you don't" or cond_str == "you didn't":
			cond_ok = not last_succeeded
		else:
			cond_ok = evaluate_condition(cond_str, source, engine, owner_id)
		if not cond_ok:
			_run_clause_chain(clauses, idx + 1, source, target, engine, owner_id, false)
			return
		c = inner_eff
		c_lower = c.to_lower()

	var next_step := func(did_ok: bool):
		_run_clause_chain(clauses, idx + 1, source, target, engine, owner_id, did_ok)

	if ("at the beginning of the next end step" in c_lower or "at the beginning of your next end step" in c_lower or "at the beginning of the end step" in c_lower) and engine and engine.has_method("register_delayed_end_step_trigger"):
		var only_own := "your next end step" in c_lower
		var cleaned_del := c
		for del_tok in ["at the beginning of your next end step,", "at the beginning of your next end step", "at the beginning of the next end step,", "at the beginning of the next end step", "at the beginning of the end step,", "at the beginning of the end step"]:
			var dp := cleaned_del.to_lower().find(del_tok)
			if dp != -1:
				cleaned_del = (cleaned_del.substr(0, dp) + cleaned_del.substr(dp + del_tok.length())).strip_edges()
		var del_tgt: Variant = target if target != null else source
		engine.register_delayed_end_step_trigger(cleaned_del, source, del_tgt, owner_id, only_own)
		_run_clause_chain(clauses, idx + 1, source, target, engine, owner_id, true)
		return

	# Handle "<action> unless that player / its controller / they pays {cost}" (e.g. Rhystic Study, Mystic Remora, Esper Sentinel)
	var tax_rx := MagicRules.rx("^(.*?)\\s+unless\\s+(?:that player|its controller|they)\\s+pays?\\s+((?:\\{[^\\}]+\\})+)")
	var tax_m := tax_rx.search(c_lower)
	if tax_m:
		var inner_eff := tax_m.get_string(1).strip_edges()
		var tax_cost := tax_m.get_string(2).strip_edges().to_upper()
		var taxed_pid: int = -1
		if target is int and int(target) > 0:
			taxed_pid = int(target)
		elif target is Node3D and is_instance_valid(target) and engine:
			taxed_pid = engine.get_card_owner_id(target)
		elif engine and engine.turn_manager:
			taxed_pid = engine.turn_manager.active_player_id
		var src_name := str(source.card_data.get("name", "Trigger")) if source else "Trigger"
		var run_taxed_eff := func():
			if inner_eff.begins_with("you may "):
				var may_act := inner_eff.substr(8).strip_edges()
				if engine and owner_id == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
					engine.hud_manager.open_choice_popup(
						"%s (Optional)" % src_name.to_upper(),
						["Yes: %s" % may_act.capitalize(), "No (Decline)"],
						func(choice_idx: int):
							if choice_idx == 0:
								_execute_clause_async(may_act, source, target, engine, owner_id, next_step)
							else:
								next_step.call(false)
					)
					return
				_execute_clause_async(may_act, source, target, engine, owner_id, next_step)
			else:
				_execute_clause_async(inner_eff, source, target, engine, owner_id, next_step)

		if taxed_pid > 0 and engine:
			if taxed_pid == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
				engine.hud_manager.open_choice_popup(
					"%s — PAY %s?" % [src_name.to_upper(), tax_cost],
					["Pay %s" % tax_cost, "Decline (%s)" % inner_eff.capitalize()],
					func(p_idx: int):
						if p_idx == 0 and engine.can_pay_and_drain_cost(tax_cost, taxed_pid, {}):
							if engine.event_ledger:
								engine.event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": "P%d paid %s for %s" % [taxed_pid, tax_cost, src_name]})
							next_step.call(false)
						else:
							run_taxed_eff.call()
				)
				return
			elif taxed_pid != engine.local_player_id:
				if engine.can_pay_and_drain_cost(tax_cost, taxed_pid, {}):
					if engine.event_ledger:
						engine.event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": "P%d paid %s for %s" % [taxed_pid, tax_cost, src_name]})
					next_step.call(false)
					return
		run_taxed_eff.call()
		return

	# Handle "You may <effect>" interactively for local player
	if c_lower.begins_with("you may "):
		var inner_action := c.substr(8).strip_edges()
		if engine and owner_id == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
			var src_name := str(source.card_data.get("name", "Card")) if source else "Ability"
			engine.hud_manager.open_choice_popup(
				"%s (Optional)" % src_name.to_upper(),
				["Yes: %s" % inner_action.capitalize(), "No (Decline)"],
				func(choice_idx: int):
					if choice_idx == 0:
						_execute_clause_async(inner_action, source, clause_target, engine, owner_id, next_step)
					else:
						next_step.call(false)
			)
			return
		c = inner_action

	_execute_clause_async(c, source, clause_target, engine, owner_id, next_step)

static func _execute_clause_async(clause: String, source: Node3D, target: Variant, engine: Node, owner_id: int, on_done: Callable) -> void:
	var c_l := clause.strip_edges().to_lower()
	if "flip a coin" in c_l and engine and engine.has_method("flip_3d_coin_for_player"):
		var won: bool = engine.flip_3d_coin_for_player(owner_id, str(source.card_data.get("name", "")) if source else "")
		on_done.call(won)
		return
	if ("roll a d20" in c_l or "roll a twenty-sided die" in c_l) and engine and engine.has_method("roll_3d_die_for_player"):
		var r20: int = engine.roll_3d_die_for_player(owner_id, 20, str(source.card_data.get("name", "")) if source else "")
		on_done.call(r20 >= 10)
		return
	if ("roll a d6" in c_l or "roll a six-sided die" in c_l) and engine and engine.has_method("roll_3d_die_for_player"):
		var r6: int = engine.roll_3d_die_for_player(owner_id, 6, str(source.card_data.get("name", "")) if source else "")
		on_done.call(r6 >= 4)
		return
	var lvl_rx := MagicRules.rx("^level\\s+(\\d+)$")
	var lvl_m := lvl_rx.search(c_l)
	if lvl_m:
		var new_lvl: int = lvl_m.get_string(1).to_int()
		if source != null and is_instance_valid(source) and source.is_on_battlefield and "class_level" in source:
			if int(source.class_level) == new_lvl - 1:
				source.class_level = new_lvl
				if source.has_method("refresh_visual_status"):
					source.refresh_visual_status()
				if engine:
					ContinuousEffectsEngine.recalculate_layers(engine.battlefield_lands, engine.battlefield_non_lands, engine)
					if engine.has_method("spawn_floating_3d_text"):
						engine.spawn_floating_3d_text(source, "Level %d!" % new_lvl, Color(0.55, 0.88, 1.0))
					if engine.has_method("check_and_queue_triggers"):
						engine.check_and_queue_triggers("CLASS_LEVEL_UP", source, owner_id)
		on_done.call(true)
		return
	if c_l == "proliferate" or c_l.begins_with("proliferate "):
		_handle_proliferate(engine, owner_id, on_done)
		return
	if ("discard" in c_l and "unless" in c_l and "sacrifice" in c_l):
		_handle_discard_unless_sacrifice(c_l, source, target, engine, owner_id, on_done)
		return
	if ("attach" in c_l and "any number" in c_l and "aura" in c_l):
		_handle_attach_any_number_auras(c_l, source, engine, owner_id, on_done)
		return
	if "sacrifice" in c_l:
		_handle_sacrifice(c_l, source, target, engine, owner_id, on_done)
		return
	if "return " in c_l and "hand" in c_l and not ("target" in c_l or " all " in c_l or " each " in c_l or "~" in c_l or "this " in c_l or "graveyard" in c_l or "exile" in c_l or "library" in c_l):
		_handle_return_to_hand(c_l, source, target, engine, owner_id, on_done)
		return
	if ("gains " in c_l or "gain " in c_l) and "your choice of " in c_l:
		_handle_temp_keywords_async(c_l, source, target, engine, owner_id, on_done)
		return
	if "connive" in c_l:
		_handle_connive(c_l, source, target, engine, owner_id, on_done)
		return
	if ("discard " in c_l or c_l.begins_with("discard") or "discards" in c_l) and not (("draw " in c_l or "draws " in c_l) and "discarded" in c_l):
		_handle_discard(c_l, target, engine, owner_id, on_done)
		return
	if "exiled with" in c_l and ("into your graveyard" in c_l or "into its owner's graveyard" in c_l):
		_handle_put_linked_exile_to_gy(source, engine, owner_id, on_done)
		return
	_execute_clause(clause, source, target, engine, owner_id)
	on_done.call(true)

static func _split_clauses(text: String) -> Array[String]:
	var out: Array[String] = []
	var normalized := text.replace("\n", ". ").replace(";", ".").replace(", then ", ". ").replace(". Then ", ". ")
	if "create " in normalized.to_lower() and "token" in normalized.to_lower() and "\"" in normalized:
		out.append(normalized.strip_edges())
		return out
	var comma_verbs := [", scry ", ", surveil ", ", draw ", ", you gain ", ", gain ", ", you lose ", ", lose ", ", discard ", ", mill ", ", create ", ", destroy ", ", exile ", ", return ", ", put ", ", tap ", ", untap "]
	var raw_parts := normalized.split(".")
	var raw_sents: Array[String] = []
	for rp in raw_parts:
		if not raw_sents.is_empty() and (raw_sents[-1].count("\"") % 2 == 1):
			raw_sents[-1] = raw_sents[-1] + "." + rp
		else:
			raw_sents.append(rp)
	var si := 0
	while si < raw_sents.size():
		var s := raw_sents[si].strip_edges()
		si += 1
		if s.is_empty(): continue
		if "look at the top " in s.to_lower() and "library" in s.to_lower():
			while si < raw_sents.size():
				var nxt := raw_sents[si].strip_edges()
				if nxt.is_empty():
					si += 1
					continue
				var nxt_l := nxt.to_lower()
				if "of them" in nxt_l or "those cards" in nxt_l or "instead if " in nxt_l or "instead of one" in nxt_l or "ferocious" in nxt_l or nxt_l.begins_with("put ") or nxt_l.begins_with("reveal ") or nxt_l.begins_with("you may put ") or nxt_l.begins_with("put the rest"):
					s = s + ". " + nxt
					si += 1
				else:
					break
			out.append(s)
			continue
		var s_low := s.to_lower()
		var is_cond := s_low.begins_with("if ") or s_low.begins_with("when ") or s_low.begins_with("whenever ") or s_low.begins_with("unless ")
		if is_cond:
			out.append(s)
			continue
		if "\"" in s and ("gains \"" in s_low or "gain \"" in s_low or "has \"" in s_low or "have \"" in s_low):
			out.append(s)
			continue
		var sub_norm := s
		for comma_verb in comma_verbs:
			if comma_verb == ", put " and "search your library" in s_low:
				continue
			sub_norm = sub_norm.replace(comma_verb, ". " + comma_verb.substr(2))
		for sub_sent in sub_norm.split("."):
			var ss := sub_sent.strip_edges()
			if ss.is_empty(): continue
			for p in _split_compound_and(ss):
				if not p.is_empty(): out.append(p)
	return out

static func _split_compound_and(sentence: String) -> Array[String]:
	var verbs := [
		" and draw ", " and gain ", " and gains ", " and you gain ", " and lose ", " and loses ", " and you lose ",
		" and create ", " and destroy ", " and exile ", " and return ", " and put ",
		" and tap ", " and untap ", " and mill ", " and scry ", " and surveil ", " and discard ",
		" and fights ", " and fight "
	]
	var lower := sentence.to_lower()
	for v in verbs:
		var idx := lower.find(v)
		if idx != -1:
			var left := sentence.substr(0, idx).strip_edges()
			var right := sentence.substr(idx + 5).strip_edges()
			if "until end of turn" in lower and not ("until end of turn" in left.to_lower()):
				left += " until end of turn"
			var res: Array[String] = []
			if not left.is_empty(): res.append(left)
			res.append_array(_split_compound_and(right))
			return res
	return [sentence]

static func _execute_clause(clause: String, source: Node3D, target: Variant, engine: Node, owner_id: int) -> void:
	var c_attr_chk := clause.strip_edges().to_lower()
	if "open an attraction" in c_attr_chk or "open a attraction" in c_attr_chk or ("open " in c_attr_chk and "attraction" in c_attr_chk):
		_handle_open_attraction(c_attr_chk, engine, owner_id)
		return
	if "roll to visit" in c_attr_chk and "attraction" in c_attr_chk:
		if engine and engine.has_method("roll_to_visit_attractions"):
			engine.roll_to_visit_attractions(owner_id)
		return
	var c := clause.to_lower().strip_edges()
	if c.is_empty(): return

	if ("gains \"" in c or "gain \"" in c) and clause.find("\"") != -1:
		var qs := clause.find("\"")
		var qe := clause.find("\"", qs + 1)
		if qe > qs:
			var q_inner := clause.substr(qs + 1, qe - qs - 1).strip_edges()
			var q_low := q_inner.to_lower()
			if "would deal combat damage to a player" in q_low and "prevent that damage" in q_low:
				for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
					n.set_meta("combat_damage_prevent_draw_eot", {
						"half": ("half" in q_low),
						"draw_both": ("its controller and that player" in q_low or "each draw" in q_low)
					})
				return
			var q_pa: Dictionary = OracleParser.parse_oracle_text(q_inner)
			var q_trigs: Array = q_pa.get("triggered_abilities", [])
			var q_acts: Array = q_pa.get("activated_abilities", [])
			if not q_trigs.is_empty() or not q_acts.is_empty():
				for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
					var cur_tga: Dictionary = n.get_meta("temp_granted_abilities") if n.has_meta("temp_granted_abilities") else {"activated_abilities": [], "triggered_abilities": []}
					for qt in q_trigs: (cur_tga["triggered_abilities"] as Array).append(qt)
					for qa in q_acts: (cur_tga["activated_abilities"] as Array).append(qa)
					n.set_meta("temp_granted_abilities", cur_tga)
				return
	if ("look at the top " in c or "reveal the top " in c) and "library" in c:
		_handle_look_top_cards(c, engine, owner_id); return
	if ("on top of" in c or "on the bottom of" in c) and "library" in c:
		_handle_put_on_library(c, source, target, engine, owner_id); return
	if "search your library" in c or "searches their library" in c or "search their library" in c:
		_handle_library_search(c, engine, owner_id, target); return
	if ("whenever a player taps" in c or "whenever you tap" in c) and "for mana" in c and engine and "eot_mana_bonuses" in engine:
		var flt := "land"
		for l_sub in ["island", "swamp", "mountain", "forest", "plains"]:
			if l_sub in c: flt = l_sub; break
		var add_col := ""
		for sm in _MANA_SYM_REGEX.search_all(c.to_upper()):
			add_col = sm.get_string(1)
			break
		engine.eot_mana_bonuses.append({"filter": flt, "add_color": add_col, "all_players": "a player" in c, "owner_id": owner_id})
		return
	if "become the monarch" in c or "becomes the monarch" in c:
		if engine: engine.set_monarch(owner_id)
		return
	if "take the initiative" in c:
		if engine: engine.set_initiative(owner_id)
		return
	if "venture into the dungeon" in c:
		if engine and engine.has_method("advance_dungeon_for_player"):
			engine.advance_dungeon_for_player(owner_id, "")
		return
	if "the ring tempts you" in c:
		if engine and engine.has_method("tempt_by_ring"):
			engine.tempt_by_ring(owner_id)
		return
	if c.begins_with("earthbend ") or "earthbend " in c:
		_handle_earthbend(c, target, engine, owner_id); return
	if ("change the target" in c or "choose new targets" in c) and target != null and engine:
		var r_req := ""
		if target is Node3D and is_instance_valid(target):
			var tn := target as Node3D
			r_req = str(tn.get_meta("target_requirement")) if tn.has_meta("target_requirement") else OracleParser.extract_target_requirement(str(MagicRules.get_card_attribute(tn.card_data, "oracle_text", "")))
			if not r_req.is_empty() and owner_id == engine.local_player_id and engine.hud_manager:
				engine.hud_manager.start_generic_targeting("REDIRECT TARGET (%s)" % r_req.to_upper(), func(nt):
					if is_instance_valid(tn): tn.set_meta("chosen_target", nt)
				, r_req, tn)
			elif not r_req.is_empty() and engine.ai_controller:
				var ai_nt = engine.ai_controller.pick_ai_target(owner_id, r_req)
				if ai_nt != null: tn.set_meta("chosen_target", ai_nt)
		elif target is Object and "target_ref" in target:
			r_req = str(target.target_requirement) if "target_requirement" in target else ""
			if not r_req.is_empty() and owner_id == engine.local_player_id and engine.hud_manager:
				engine.hud_manager.start_generic_targeting("REDIRECT TARGET (%s)" % r_req.to_upper(), func(nt):
					target.target_ref = nt
				, r_req, target.source_card)
		return
	if "end the turn" in c:
		if engine and engine.has_method("end_the_turn_now"):
			engine.end_the_turn_now()
		return
	if "can't lose the game" in c:
		if engine:
			var cl_m: Dictionary = engine.get_meta("cant_lose_until_eot") if engine.has_meta("cant_lose_until_eot") else {}
			cl_m[owner_id] = true
			engine.set_meta("cant_lose_until_eot", cl_m)
		return
	if "you win the game" in c or "win the game" in c:
		if engine and engine.has_method("declare_player_wins"):
			engine.declare_player_wins(owner_id, "%s wins the game!" % engine.get_player_display_name(owner_id))
		return
	if "loses the game" in c or "lose the game" in c:
		var lose_pid := -1
		if target is int: lose_pid = int(target)
		elif "you lose" in c: lose_pid = owner_id
		if lose_pid > 0 and engine and engine.has_method("can_player_lose") and engine.can_player_lose(lose_pid):
			engine._eliminate_player(lose_pid)
		return
	if "becomes day" in c:
		if engine: engine.set_day_night("Day")
		return
	if "becomes night" in c:
		if engine: engine.set_day_night("Night")
		return
	if "fateseal " in c:
		var fs_n := maxi(1, _extract_number(c, "fateseal "))
		var fs_opp := -1
		if target is int and int(target) != owner_id:
			fs_opp = int(target)
		else:
			for op_f in [1, 2, 3, 4]:
				if op_f != owner_id and engine and not engine.is_player_eliminated(op_f):
					fs_opp = op_f; break
		if fs_opp > 0 and engine:
			var opp_lib: Array = engine.library_stack if fs_opp == engine.local_player_id else engine.player_libraries.get(fs_opp, [])
			var peek_cnt := mini(fs_n, opp_lib.size())
			var fs_cards: Array = []
			for _fi in range(peek_cnt):
				fs_cards.append(opp_lib.pop_back())
			for fc_n in fs_cards:
				if is_instance_valid(fc_n):
					var is_threat := not MagicRules.is_land(fc_n.card_data)
					if is_threat:
						engine.zone_manager.move_to_bottom_library(fc_n)
					else:
						engine.zone_manager.move_to_top_library(fc_n)
		return
	if "clash" in c:
		if engine:
			var my_lib: Array = engine.library_stack if owner_id == engine.local_player_id else engine.player_libraries.get(owner_id, [])
			var opp_c := -1
			for op_cl in [1, 2, 3, 4]:
				if op_cl != owner_id and not engine.is_player_eliminated(op_cl):
					opp_c = op_cl; break
			var opp_lib_c: Array = engine.library_stack if opp_c == engine.local_player_id else engine.player_libraries.get(opp_c, [])
			var my_mv := -1
			var opp_mv := -1
			if not my_lib.is_empty() and is_instance_valid(my_lib[-1]):
				my_mv = int(float(my_lib[-1].card_data.get("cmc", 0.0)))
			if not opp_lib_c.is_empty() and is_instance_valid(opp_lib_c[-1]):
				opp_mv = int(float(opp_lib_c[-1].card_data.get("cmc", 0.0)))
			var won_clash: bool = my_mv > opp_mv
			engine.set_meta("last_clash_won", won_clash)
			if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
				engine.hud_manager.show_toast("Clash: MV %d vs %d (%s)" % [my_mv, opp_mv, "WON!" if won_clash else "Lost"], Color(0.95, 0.82, 0.35, 1.0))
		return
	if c == "populate" or " populate" in c:
		if engine:
			var tok_cands: Array[Node3D] = []
			for p in engine.battlefield_non_lands:
				if is_instance_valid(p) and p.is_on_battlefield and bool(p.get("is_token")) and engine.get_card_controller_id(p) == owner_id and MagicRules.is_creature(p.card_data, 0, p):
					tok_cands.append(p)
			if not tok_cands.is_empty():
				var best_tok: Node3D = tok_cands[0]
				for tc_p in tok_cands:
					if int(tc_p.dynamic_power) + int(tc_p.dynamic_toughness) > int(best_tok.dynamic_power) + int(best_tok.dynamic_toughness):
						best_tok = tc_p
				if engine.has_method("spawn_token_copy"):
					engine.spawn_token_copy(best_tok)
		return
	if c == "explore" or c.begins_with("explore") or " explores" in c:
		if engine:
			var exp_lib: Array = engine.library_stack if owner_id == engine.local_player_id else engine.player_libraries.get(owner_id, [])
			if not exp_lib.is_empty():
				var top_e: Node3D = exp_lib.pop_back()
				if is_instance_valid(top_e):
					if MagicRules.is_land(top_e.card_data):
						engine.zone_manager.move_to_hand(top_e)
					else:
						if source != null and is_instance_valid(source) and source.has_method("modify_counters"):
							source.modify_counters(1)
						engine.zone_manager.move_to_graveyard(top_e)
		return
	if c.begins_with("suspect ") or " suspect " in c:
		for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
			if n.has_method("has_custom_status") and not n.has_custom_status("Suspected") and n.has_method("toggle_custom_status"):
				n.toggle_custom_status("Suspected")
		return
	if c.begins_with("exert ") or "you may exert" in c or " exert " in c:
		var ex_n: Node3D = target as Node3D if (target is Node3D and is_instance_valid(target)) else source
		if ex_n != null and is_instance_valid(ex_n):
			ex_n.set_meta("exerted_skip_untap", true)
		return
	if c == "proliferate" or c.begins_with("proliferate "):
		if engine:
			for p_node in engine.battlefield_lands + engine.battlefield_non_lands:
				if not is_instance_valid(p_node): continue
				if "counter_amount" in p_node and int(p_node.counter_amount) != 0 and p_node.has_method("modify_counters"):
					p_node.modify_counters(1 if int(p_node.counter_amount) > 0 else -1)
				if "custom_counters" in p_node and p_node.custom_counters is Dictionary:
					for ck in p_node.custom_counters.keys():
						p_node.modify_named_counter(str(ck), 1)
			for pid in [1, 2, 3, 4]:
				var pc_dict: Dictionary = engine.player_counters.get(pid, {})
				for pk in pc_dict.keys():
					if int(pc_dict[pk]) > 0:
						engine.modify_player_counter(pid, str(pk), 1)
		return
	if c.begins_with("bolster ") or " bolster " in c:
		var b_n := maxi(1, _extract_number(c, "bolster "))
		if engine:
			var least_c: Node3D = null
			var least_t := 999999
			for p in engine.battlefield_non_lands:
				if is_instance_valid(p) and p.is_on_battlefield and engine.get_card_controller_id(p) == owner_id and MagicRules.is_creature(p.card_data, 0, p):
					var dt: int = int(p.dynamic_toughness) if "dynamic_toughness" in p else 0
					if dt < least_t:
						least_t = dt; least_c = p
			if least_c != null and least_c.has_method("modify_counters"):
				least_c.modify_counters(RulesReplacementAndStatic.apply_counter_replacements(least_c, "+1/+1", b_n, engine))
		return
	if c.begins_with("support ") or " support " in c:
		var sup_n := maxi(1, _extract_number(c, "support "))
		if engine:
			var placed_s := 0
			for p in engine.battlefield_non_lands:
				if placed_s >= sup_n: break
				if is_instance_valid(p) and p.is_on_battlefield and p != source and MagicRules.is_creature(p.card_data, 0, p) and engine.get_card_controller_id(p) == owner_id:
					if p.has_method("modify_counters"):
						p.modify_counters(RulesReplacementAndStatic.apply_counter_replacements(p, "+1/+1", 1, engine))
						placed_s += 1
		return
	if c.begins_with("adapt ") or " adapt " in c:
		var ad_n := maxi(1, _extract_number(c, "adapt "))
		if source != null and is_instance_valid(source) and int(source.counter_amount) <= 0 and source.has_method("modify_counters"):
			source.modify_counters(RulesReplacementAndStatic.apply_counter_replacements(source, "+1/+1", ad_n, engine))
		return
	if c.begins_with("monstrosity ") or " monstrosity " in c:
		var mon_n := maxi(1, _extract_number(c, "monstrosity "))
		if source != null and is_instance_valid(source) and source.has_method("has_custom_status") and not source.has_custom_status("Monstrous"):
			if source.has_method("modify_counters"):
				source.modify_counters(RulesReplacementAndStatic.apply_counter_replacements(source, "+1/+1", mon_n, engine))
			if source.has_method("toggle_custom_status"):
				source.toggle_custom_status("Monstrous")
			if engine and engine.has_method("check_and_queue_triggers"):
				engine.check_and_queue_triggers("MONSTROUS", source, owner_id)
		return
	if "amass " in c:
		_handle_amass(c, engine, owner_id); return
	if "becomes " in c and ("until end of turn" in c or "in addition to" in c or "loses all other" in c or "colorless" in c or "white" in c or "blue" in c or "black" in c or "red" in c or "green" in c):
		_handle_type_and_color_shift(c, source, target, engine, owner_id); return
	if ("create " in c or "creates " in c) and "token" in c:
		if "copy of" in c:
			var copy_src: Node3D = (target as Node3D) if (target is Node3D and is_instance_valid(target)) else source
			if copy_src != null and is_instance_valid(copy_src) and engine and engine.has_method("_spawn_new_token"):
				var cd: Dictionary = copy_src.card_data.duplicate(true)
				cd["type_line"] = "Token " + str(cd.get("type_line", "Creature"))
				var amt_cp := _extract_number(c, "create ")
				for _ci in range(amt_cp): engine._spawn_new_token(cd, 1, owner_id)
			return
		_handle_create_tokens(c, engine, owner_id, target); return
	if " counter" in c and ("put " in c or "remove " in c or "get " in c or "gets " in c or "double " in c or "distribute " in c):
		_handle_counters(c, source, target, engine, owner_id); return
	if "loses indestructible" in c:
		for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
			n.set_meta("lost_indestructible_until_eot", true)
			n.refresh_visual_status()
		return
	if ("would die" in c or "would be put into a graveyard" in c) and "exile it instead" in c:
		for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
			n.set_meta("exile_on_death_until_eot", true)
		return
	if "change the target of target" in c or "choose new targets for target" in c:
		_handle_redirect_target(target, engine, owner_id); return
	if ("copy target" in c and ("spell" in c or "ability" in c)):
		_handle_copy_spell(target, engine, owner_id); return
	if "copy" in c and ("the exiled card" in c or "exiled with" in c):
		if source != null and is_instance_valid(source) and source.has_meta("linked_exiled_cards"):
			var linked_cp: Array = source.get_meta("linked_exiled_cards")
			if not linked_cp.is_empty():
				var ex_c: Variant = linked_cp[0]
				if ex_c is Node3D and is_instance_valid(ex_c):
					if "token" in c and engine and engine.has_method("spawn_token_copy"):
						engine.spawn_token_copy(ex_c as Node3D)
					else:
						_handle_copy_spell(ex_c, engine, owner_id)
		return
	if "discover " in c:
		var d_val := _extract_number(c, "discover ")
		if engine and engine.has_method("trigger_cascade_or_discover"):
			engine.trigger_cascade_or_discover(owner_id, d_val, true)
		return
	if "counter target" in c or c.begins_with("counter "):
		_handle_counter_spell(target, engine, c); return
	if ("draw " in c or "draws " in c) and ("card" in c or c.ends_with("draws")):
		_handle_draw(c, engine, owner_id, target); return
	if "manifest dread" in c:
		_handle_manifest_dread(engine, owner_id); return
	if ("manifests the top card" in c or "manifest the top card" in c) and "library" in c:
		_handle_manifest_top(c, target, engine, owner_id); return
	if "exile the top " in c and "library" in c or "exiles the top " in c and "library" in c:
		_handle_impulse_exile(c, engine, owner_id, target); return
	if "from among the exiled cards" in c and "cast " in c and "without paying" in c and engine:
		var ex_grp: Array = engine.get_meta("last_impulse_exiled_cards") if engine.has_meta("last_impulse_exiled_cards") else []
		for ec in ex_grp:
			if ec is Node3D and is_instance_valid(ec):
				ec.set_meta("playable_from_exile", true)
				ec.set_meta("playable_by_pid", owner_id)
				ec.set_meta("cast_without_paying_mana_cost", true)
		engine.refresh_playable_card_glows()
		return
	if "mill " in c or "mills " in c:
		_handle_mill(c, source, target, engine, owner_id); return
	if "discard " in c:
		_handle_discard(c, target, engine, owner_id); return
	if "deals " in c and " damage" in c:
		_handle_damage(c, source, target, engine, owner_id); return
	if " life" in c and ("gain " in c or "gains " in c or "lose " in c or "loses " in c or "pay " in c):
		_handle_life(c, engine, owner_id, target); return
	if "empower jace" in c:
		_handle_empower_jace(c, engine, owner_id); return
	if ("look at the top " in c or "reveal the top " in c) and "library" in c:
		_handle_look_top_cards(c, engine, owner_id); return
	if c.begins_with("scry ") or " scry " in c:
		_handle_scry_or_surveil(c, engine, owner_id, false); return
	if c.begins_with("surveil ") or " surveil " in c:
		_handle_scry_or_surveil(c, engine, owner_id, true); return
	if "at the beginning of the next end step" in c and engine and engine.turn_manager:
		var eff_part := c.substr(c.find(",") + 1).strip_edges() if "," in c else c
		engine.turn_manager.delayed_triggers.append({"phase": TurnManager.TurnPhase.END, "effect": eff_part, "source": source, "target": target, "owner_id": owner_id})
		return
	if "take an extra turn" in c and engine and engine.turn_manager:
		engine.turn_manager.extra_turn_queue.append(owner_id)
		return
	if "additional combat phase" in c and engine and engine.turn_manager:
		engine.turn_manager.extra_combat_phases += 1
		return
	if "gain control of " in c:
		var bound_list: Array = source.get_meta("bound_control_targets") if (source != null and is_instance_valid(source) and source.has_meta("bound_control_targets") and source.get_meta("bound_control_targets") is Array) else []
		for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
			n.set_meta("control_override_player_id", owner_id)
			if "until end of turn" in c:
				n.set_meta("control_until_eot", true)
			elif "for as long as you control" in c and source != null and is_instance_valid(source):
				n.set_meta("control_bound_source_id", source.get_instance_id())
				n.set_meta("control_bound_controller_id", owner_id)
				if not (n in bound_list):
					bound_list.append(n)
			engine.zone_manager.update_battlefield_positions(true)
		if source != null and is_instance_valid(source) and not bound_list.is_empty():
			source.set_meta("bound_control_targets", bound_list)
		return
	if "exile " in c and ("return it" in c or "return that card" in c) and "battlefield" in c:
		var is_delayed_flk: bool = ("next end step" in c or "at end of turn" in c)
		var req_apid_flk: int = owner_id if "your next end step" in c else -1
		var enter_tapped_flk: bool = ("tapped" in c)
		var to_your_ctrl: bool = ("your control" in c)
		for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
			if engine:
				var ret_ctrl: int = owner_id if to_your_ctrl else engine.get_card_owner_id(n)
				engine._on_card_to_exile(n)
				if is_delayed_flk and engine.turn_manager:
					var n_ref := n
					var eng_ref := engine
					engine.turn_manager.delayed_triggers.append({
						"phase": TurnManager.TurnPhase.END,
						"owner_id": owner_id,
						"active_player_id_filter": req_apid_flk,
						"callback": func():
							if not is_instance_valid(eng_ref) or not is_instance_valid(n_ref): return
							var n_own: int = eng_ref.get_card_owner_id(n_ref)
							var ex_arr: Array = eng_ref.exile_stack if n_own == eng_ref.local_player_id else eng_ref.player_exile.get(n_own, [])
							if n_ref in ex_arr:
								eng_ref.zone_manager.move_to_battlefield_from_zone(n_ref, ret_ctrl, enter_tapped_flk)
					})
				else:
					engine.zone_manager.move_to_battlefield_from_zone(n, ret_ctrl, enter_tapped_flk)
		return
	if ("becomes a " in c or "become a " in c) and ("creature" in c or "base power" in c):
		_handle_animate_permanent(c, source, target, engine, owner_id); return
	if "base power and toughness " in c:
		_handle_set_base_pt(c, source, target, engine, owner_id); return
	if "switch " in c and "power and toughness" in c:
		for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
			var cur_sw: bool = n.has_meta("pt_switched") and bool(n.get_meta("pt_switched"))
			n.set_meta("pt_switched", not cur_sw)
		return
	if "fights " in c or " fight " in c:
		_handle_fight(source, target, engine); return
	if "goad " in c:
		for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
			if "goaded_by_player_id" in n:
				n.goaded_by_player_id = owner_id
				n.refresh_visual_status()
		return
	if "sacrifice" in c:
		_handle_sacrifice(c, source, target, engine, owner_id); return
	if ("gains " in c or "gain " in c) and ("until end of turn" in c or "target " in c or "creatures you control" in c):
		_handle_temp_keywords(c, source, target, engine, owner_id)
		if _PT_REGEX.search(c) == null: return
	if "until end of turn" in c and (_PT_REGEX.search(c) != null or ("+x/+x" in c and "difference between its power and toughness" in c)):
		_handle_temp_pt(c, source, target, engine, owner_id); return
	if "{e}" in c or "energy counter" in c or " counter" in c:
		_handle_counters(c, source, target, engine, owner_id); return
	if "permanents you control phase out" in c and engine:
		for p in engine.battlefield_lands + engine.battlefield_non_lands:
			if is_instance_valid(p) and p.is_on_battlefield and engine.get_card_controller_id(p) == owner_id:
				p.set_meta("phased_out", true)
				p.visible = false
		return
	if ("protection from everything" in c or "life total can't change" in c) and engine:
		if not engine.player_statuses.has(owner_id): engine.player_statuses[owner_id] = []
		if "protection from everything" in c and not ("Protected" in engine.player_statuses[owner_id]):
			engine.player_statuses[owner_id].append("Protected")
		if "life total can't change" in c and not ("Life Locked" in engine.player_statuses[owner_id]):
			engine.player_statuses[owner_id].append("Life Locked")
		engine.refresh_command_info_stations()
		return
	if "exile all graveyards" in c and engine:
		for gy_arr in [engine.graveyard_stack, engine.player_graveyards.get(1, []), engine.player_graveyards.get(2, []), engine.player_graveyards.get(3, []), engine.player_graveyards.get(4, [])]:
			for gc in gy_arr.duplicate():
				if is_instance_valid(gc): engine._on_card_to_exile(gc)
		return
	if c.begins_with("exile ") or " exile " in c:
		if "from your hand" in c and engine:
			var h_pool: Array = engine.hand_cards if owner_id == engine.local_player_id else engine.player_hands.get(owner_id, [])
			var mv_rx := MagicRules.rx("mana value (\\d+) or less")
			var mv_m := mv_rx.search(c)
			var max_mv: int = mv_m.get_string(1).to_int() if mv_m else 999
			var matches_h: Array = []
			for hc in h_pool:
				if not is_instance_valid(hc): continue
				var htl := MagicRules.get_card_type_line(hc.card_data).to_lower()
				if "instant" in c and not ("instant" in htl): continue
				if "sorcery" in c and not ("sorcery" in htl): continue
				if "artifact" in c and not ("artifact" in htl): continue
				if "creature" in c and not ("creature" in htl): continue
				if "nonland" in c and "land" in htl: continue
				if int(round(float(hc.card_data.get("cmc", 0.0)))) > max_mv: continue
				matches_h.append(hc)
			if not matches_h.is_empty():
				var do_link_exile := func(chosen_hc: Node3D):
					if not is_instance_valid(chosen_hc): return
					if owner_id == engine.local_player_id:
						engine.hand_cards.erase(chosen_hc)
						engine.zone_manager.update_hand_positions(true)
					else:
						engine.player_hands.get(owner_id, []).erase(chosen_hc)
						engine.zone_manager.update_opponent_hand_positions(owner_id, true)
					if source != null and is_instance_valid(source):
						var lk_h: Array = source.get_meta("linked_exiled_cards") if source.has_meta("linked_exiled_cards") else []
						lk_h.append(chosen_hc)
						source.set_meta("linked_exiled_cards", lk_h)
						chosen_hc.set_meta("exiled_under_card", source)
					engine._on_card_to_exile(chosen_hc)
				if owner_id == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_zone_viewer"):
					engine.hud_manager.open_zone_viewer("EXILE CARD — %s" % (str(source.card_data.get("name", "Imprint")) if source else "Imprint"), matches_h, owner_id, do_link_exile)
				else:
					do_link_exile.call(matches_h[0])
			return
		var targets_to_exile: Array[Node3D] = []
		if ("that card" in c or "from your graveyard" in c or "from a graveyard" in c or "from their graveyard" in c) and not ("all " in c or "each " in c):
			if target is Node3D and is_instance_valid(target) and target != source:
				targets_to_exile.append(target as Node3D)
		else:
			targets_to_exile = _resolve_affected_permanents(c, source, target, engine, owner_id)
		var is_ltb_exile := ("until " in c and "leaves the battlefield" in c)
		var ex_ctrls: Array = engine.get_meta("exiled_controllers_this_spell") if (engine and engine.has_meta("exiled_controllers_this_spell")) else []
		for n in targets_to_exile:
			if not is_instance_valid(n): continue
			if engine:
				ex_ctrls.append(engine.get_card_controller_id(n))
				if "dynamic_power" in n:
					engine.set_meta("last_target_power", maxi(0, int(n.dynamic_power)))
			if source != null and is_instance_valid(source) and n != source:
				if is_ltb_exile:
					var ltb_arr: Array = source.get_meta("ltb_return_cards") if source.has_meta("ltb_return_cards") else []
					ltb_arr.append(n)
					source.set_meta("ltb_return_cards", ltb_arr)
				var lk_arr: Array = source.get_meta("linked_exiled_cards") if source.has_meta("linked_exiled_cards") else []
				if not (n in lk_arr):
					lk_arr.append(n)
					source.set_meta("linked_exiled_cards", lk_arr)
				n.set_meta("exiled_under_card", source)
			if engine: engine._on_card_to_exile(n)
		if engine:
			engine.set_meta("exiled_controllers_this_spell", ex_ctrls)
			engine.set_meta("last_exiled_nodes_this_spell", targets_to_exile)
		return
	if c.begins_with("destroy ") or " destroy " in c:
		var allow_regen: bool = not ("can't be regenerated" in c or "cannot be regenerated" in c)
		var dest_list: Array[Node3D] = []
		if ("that creature" in c or "that permanent" in c) and source != null and is_instance_valid(source) and source.has_meta("bound_control_targets"):
			var bc_t: Variant = source.get_meta("bound_control_targets")
			if bc_t is Array:
				for bn in bc_t:
					if bn is Node3D and is_instance_valid(bn) and bool(bn.is_on_battlefield):
						dest_list.append(bn as Node3D)
			source.remove_meta("bound_control_targets")
		else:
			dest_list = _resolve_affected_permanents(c, source, target, engine, owner_id)
		for n in dest_list:
			if engine and is_instance_valid(n):
				engine.set_meta("last_target_controller_id", engine.get_card_controller_id(n))
			if n.has_method("has_keyword") and bool(n.has_keyword("indestructible")): continue
			if engine and engine.has_method("try_save_from_destruction") and engine.try_save_from_destruction(n, allow_regen):
				continue
			if engine: engine._on_card_to_graveyard(n)
		return
	if not ("search" in c or "library" in c) and ("return " in c or "put " in c) and ("onto the battlefield" in c or "to the battlefield" in c):
		var ret_nodes: Array[Node3D] = []
		if ("that card" in c or "return it" in c) and engine and engine.has_meta("last_exiled_nodes_this_spell"):
			var le_v: Variant = engine.get_meta("last_exiled_nodes_this_spell")
			if le_v is Array:
				for ln in le_v:
					if ln is Node3D and is_instance_valid(ln): ret_nodes.append(ln as Node3D)
		if ret_nodes.is_empty() and target is Node3D and is_instance_valid(target):
			ret_nodes.append(target as Node3D)
		if not ret_nodes.is_empty() and engine:
			var is_del_ret: bool = ("next end step" in c or "at end of turn" in c)
			var req_apid_r: int = owner_id if "your next end step" in c else -1
			var to_your_r: bool = ("your control" in c) or (not ("owner's control" in c) and not ("its owner" in c))
			var tap_r: bool = ("tapped" in c)
			for tn_bf in ret_nodes:
				var r_ctrl: int = owner_id if to_your_r else engine.get_card_owner_id(tn_bf)
				if is_del_ret and engine.turn_manager:
					var tn_ref := tn_bf
					var eng_r := engine
					engine.turn_manager.delayed_triggers.append({
						"phase": TurnManager.TurnPhase.END,
						"owner_id": owner_id,
						"active_player_id_filter": req_apid_r,
						"callback": func():
							if not is_instance_valid(eng_r) or not is_instance_valid(tn_ref): return
							var t_own: int = eng_r.get_card_owner_id(tn_ref)
							var ex_a: Array = eng_r.exile_stack if t_own == eng_r.local_player_id else eng_r.player_exile.get(t_own, [])
							if tn_ref in ex_a:
								eng_r.zone_manager.move_to_battlefield_from_zone(tn_ref, r_ctrl, tap_r)
					})
				else:
					engine.zone_manager.move_to_battlefield_from_zone(tn_bf, r_ctrl, tap_r)
					if "tapped and attacking" in c and engine.has_method("set_creature_entering_attacking"):
						engine.set_creature_entering_attacking(tn_bf, r_ctrl, source)
		return
	if "return " in c and "hand" in c:
		for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
			if engine: engine._on_card_returned_to_hand(n)
		return
	if c.begins_with("tap ") or " tap target" in c or " tap all" in c:
		for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
			if not n.is_tapped: n.toggle_tap()
		return
	if c.begins_with("regenerate ") or " regenerate " in c:
		for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
			if "regeneration_shields" in n:
				n.regeneration_shields += 1
				if n.has_method("refresh_visual_status"): n.refresh_visual_status()
		return
	if c.begins_with("untap ") or " untap target" in c or " untap all" in c:
		for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
			if n.is_tapped:
				if n.has_method("get_named_counter") and n.get_named_counter("stun") > 0:
					n.modify_named_counter("stun", -1)
				else:
					n.toggle_tap()
		return
	if "attach " in c and engine:
		if source and is_instance_valid(source) and target is Node3D and is_instance_valid(target):
			engine.zone_manager.attach_card_to_creature(source, target, false)
		return
	if ("meld them into " in c or "meld " in c) and engine and engine.has_method("try_meld_permanent"):
		if engine.try_meld_permanent(source, owner_id):
			return
	if ("exile " in c and "return it to the battlefield transformed" in c) or ("exile it, then return it to the battlefield transformed" in c):
		var rt_node: Node3D = (target as Node3D) if (target is Node3D and is_instance_valid(target) and "target" in c) else source
		if rt_node and is_instance_valid(rt_node) and rt_node.has_method("transform_card"):
			if rt_node.has_method("clear_counters"): rt_node.clear_counters()
			rt_node.is_tapped = false
			rt_node.rotation_degrees.y = 0.0
			rt_node.has_summoning_sickness = true
			rt_node.transform_card(1, false)
			if MagicRules.is_planeswalker(rt_node.card_data, 1) and rt_node.has_method("modify_named_counter"):
				var pw_loy := str(MagicRules.get_card_attribute(rt_node.card_data, "loyalty", "0", 1)).to_int()
				if pw_loy > 0:
					rt_node.modify_named_counter("loyalty", pw_loy)
			if engine:
				engine.check_and_queue_triggers("ETB", rt_node)
				engine.run_state_based_actions()
		return
	if c.begins_with("transform all ") or " transform all " in c:
		if engine:
			var want_human := "human" in c
			for p_tr in engine.battlefield_non_lands:
				if not is_instance_valid(p_tr) or not p_tr.has_method("transform_card"): continue
				var pf_i: int = int(p_tr.get("active_face_index")) if "active_face_index" in p_tr else 0
				if want_human and not ("human" in MagicRules.get_effective_type_line(p_tr.card_data, pf_i, p_tr).to_lower()): continue
				p_tr.transform_card()
			engine.run_state_based_actions()
		return
	if c.begins_with("transform") or " transform " in c:
		var tr_tgt: Node3D = (target as Node3D) if (target is Node3D and is_instance_valid(target) and "target" in c) else source
		if tr_tgt and is_instance_valid(tr_tgt) and tr_tgt.has_method("transform_card"):
			tr_tgt.transform_card()
			if engine: engine.run_state_based_actions()
		return
	if "add " in c and engine:
		_handle_add_mana(clause, source, engine, owner_id)

# --- ACTION HANDLERS ---

static func _handle_draw(c: String, engine: Node, owner_id: int, target: Variant) -> void:
	if not engine: return
	var use_max_disc := ("greatest number of cards" in c and "discarded" in c)
	var use_that_many_disc := ("that many" in c and "discarded" in c) or ("equal to the number of cards" in c and "discarded" in c and not use_max_disc)
	var draw_kw := "draws " if ("draws " in c and not ("draw " in c)) else "draw "
	var base_amount := 0 if (use_max_disc or use_that_many_disc) else _extract_number(c, draw_kw)
	var affected := _resolve_affected_players(c, engine, owner_id, target)
	if (use_max_disc or use_that_many_disc) and not ("each player" in c or "each opponent" in c or "target " in c) and engine.has_meta("last_discard_players"):
		var ldp: Variant = engine.get_meta("last_discard_players")
		if ldp is Array and not (ldp as Array).is_empty():
			affected = []
			for lp in ldp: affected.append(int(lp))
	var disc_by_pid: Dictionary = engine.get_meta("last_discarded_by_pid") if engine.has_meta("last_discarded_by_pid") else {}
	var max_disc: int = int(engine.get_meta("last_discarded_max")) if engine.has_meta("last_discarded_max") else 0
	var total_drawn: int = 0
	for pid in affected:
		var amount := max_disc if use_max_disc else (int(disc_by_pid.get(pid, 0)) if use_that_many_disc else base_amount)
		total_drawn += amount
		for i in range(amount):
			if pid == engine.local_player_id: engine.draw_card()
			else: engine._draw_opponent_card(pid)
	engine.set_meta("last_drawn_count", total_drawn)

static func _handle_impulse_exile_cards(amount: int, engine: Node, owner_id: int) -> Array[Node3D]:
	var exiled: Array[Node3D] = []
	if not engine: return exiled
	var lib: Array = engine.library_stack if owner_id == engine.local_player_id else engine.player_libraries.get(owner_id, [])
	for i in range(amount):
		if lib.is_empty(): break
		var top_card: Node3D = lib.pop_back()
		if owner_id == engine.local_player_id:
			engine.player_libraries.get(owner_id, []).erase(top_card)
		if is_instance_valid(top_card):
			if top_card.has_method("make_active"): top_card.make_active(top_card.card_data)
			engine.connect_card_signals(top_card)
			top_card.set_meta("playable_from_exile", true)
			top_card.set_meta("playable_by_pid", owner_id)
			if engine.turn_manager:
				top_card.set_meta("playable_until_turn", engine.turn_manager.turn_number)
			engine._on_card_to_exile(top_card)
			exiled.append(top_card)
	if engine.zone_manager:
		engine.zone_manager.update_zone_counters()
	return exiled

static func _handle_impulse_exile(c: String, engine: Node, owner_id: int, target: Variant = null) -> void:
	var amount := _extract_number(c, "exiles the top ") if "exiles the top " in c else _extract_number(c, "exile the top ")
	var lib_pid := owner_id
	if "opponent" in c and engine:
		if target is int and int(target) > 0 and int(target) != owner_id:
			lib_pid = int(target)
		else:
			for pid in [1, 2, 3, 4]:
				if pid != owner_id and int(engine.player_life.get(pid, 0)) > 0:
					lib_pid = pid; break
	var lib: Array = engine.library_stack if lib_pid == engine.local_player_id else engine.player_libraries.get(lib_pid, [])
	var exiled: Array = []
	for i in range(amount):
		if lib.is_empty(): break
		var top_card: Node3D = lib.pop_back()
		if lib_pid == engine.local_player_id:
			engine.player_libraries.get(lib_pid, []).erase(top_card)
		if is_instance_valid(top_card):
			if top_card.has_method("make_active"): top_card.make_active(top_card.card_data)
			engine.connect_card_signals(top_card)
			top_card.set_meta("playable_from_exile", true)
			top_card.set_meta("playable_by_pid", owner_id)
			if engine.turn_manager:
				top_card.set_meta("playable_until_turn", engine.turn_manager.turn_number)
			engine._on_card_to_exile(top_card)
			exiled.append(top_card)
	engine.set_meta("last_impulse_exiled_cards", exiled)
	if engine.zone_manager:
		engine.zone_manager.update_zone_counters()

static func _manifest_card_node(card_node: Node3D, pid: int, engine: Node) -> void:
	if not is_instance_valid(card_node) or not engine or not engine.zone_manager: return
	var real_data: Dictionary = card_node.card_data.duplicate(true)
	card_node.set_meta("is_manifested", true)
	card_node.set_meta("manifested_card_data", real_data)
	var face_down_data := {
		"name": "Manifested Creature",
		"type_line": "Creature",
		"mana_cost": "",
		"cmc": 0,
		"colors": [],
		"power": "2",
		"toughness": "2",
		"oracle_text": "Face-down 2/2 manifested creature (Pay its mana cost anytime to turn face up if it's a creature card)."
	}
	card_node.card_data = face_down_data
	if card_node.has_method("make_active"): card_node.make_active(face_down_data)
	engine.zone_manager.move_to_battlefield_from_zone(card_node, pid, false)

static func _handle_manifest_top(c: String, target: Variant, engine: Node, owner_id: int) -> void:
	if not engine: return
	var pid: int = owner_id
	if "its controller" in c and target is Node3D and is_instance_valid(target):
		pid = engine.get_card_owner_id(target)
	elif "target " in c and target is int:
		pid = int(target)
	var lib: Array = engine.library_stack if pid == engine.local_player_id else engine.player_libraries.get(pid, [])
	if lib.is_empty(): return
	var top_c: Node3D = lib.pop_back()
	if pid == engine.local_player_id:
		engine.player_libraries.get(pid, []).erase(top_c)
	_manifest_card_node(top_c, pid, engine)
	if engine.zone_manager: engine.zone_manager.update_zone_counters()

static func _handle_manifest_dread(engine: Node, owner_id: int) -> void:
	if not engine: return
	var lib: Array = engine.library_stack if owner_id == engine.local_player_id else engine.player_libraries.get(owner_id, [])
	if lib.is_empty(): return
	var top_cards: Array[Node3D] = []
	for _i in range(mini(2, lib.size())):
		var tc: Node3D = lib.pop_back()
		if owner_id == engine.local_player_id:
			engine.player_libraries.get(owner_id, []).erase(tc)
		if is_instance_valid(tc): top_cards.append(tc)
	if top_cards.is_empty(): return
	if top_cards.size() == 1:
		_manifest_card_node(top_cards[0], owner_id, engine)
		return
	if owner_id == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_zone_viewer"):
		engine.hud_manager.open_zone_viewer("MANIFEST DREAD — CHOOSE 1 TO MANIFEST (OTHER -> GRAVEYARD)", top_cards, owner_id, func(chosen: Node3D):
			for tc in top_cards:
				if tc == chosen:
					_manifest_card_node(tc, owner_id, engine)
				else:
					if tc.has_method("make_active"): tc.make_active(tc.card_data)
					engine.connect_card_signals(tc)
					engine._on_card_to_graveyard(tc)
			if engine.zone_manager: engine.zone_manager.update_zone_counters()
		)
	else:
		var pick: Node3D = top_cards[0]
		for tc in top_cards:
			if MagicRules.is_creature(tc.card_data, 0, tc):
				pick = tc; break
		for tc in top_cards:
			if tc == pick:
				_manifest_card_node(tc, owner_id, engine)
			else:
				engine._on_card_to_graveyard(tc)
		if engine.zone_manager: engine.zone_manager.update_zone_counters()

static func _handle_mill(c: String, source: Node3D, target: Variant, engine: Node, owner_id: int) -> void:
	if not engine: return
	var is_half_lib: bool = ("half" in c and "library" in c)
	var base_amount := 0
	if "where x is " in c or "equal to " in c:
		var expr_sub := c.substr(c.find("where x is ") + 11) if "where x is " in c else c.substr(c.find("equal to ") + 9)
		base_amount = RulesReplacementAndStatic.evaluate_expression(expr_sub, source, target, engine, owner_id)
	if base_amount <= 0 and not ("where x is " in c or "equal to " in c):
		base_amount = _extract_number(c, "mills " if "mills " in c else "mill ")
	for pid in _resolve_affected_players(c, engine, owner_id, target):
		var lib: Array = engine.library_stack if pid == engine.local_player_id else engine.player_libraries.get(pid, [])
		var amount: int = base_amount
		if is_half_lib:
			var lib_cnt: int = lib.size()
			amount = ceili(float(lib_cnt) / 2.0) if ("rounded up" in c) else int(floor(float(lib_cnt) / 2.0))
		if amount > 0:
			for perm in engine.battlefield_non_lands + engine.battlefield_lands:
				if not is_instance_valid(perm) or not perm.is_on_battlefield: continue
				var p_ol: String = str(MagicRules.get_card_attribute(perm.card_data, "oracle_text", "")).to_lower()
				if "would mill" in p_ol and "twice that many" in p_ol:
					var p_owner: int = engine.get_card_owner_id(perm)
					if ("an opponent would mill" in p_ol and pid != p_owner) or ("you would mill" in p_ol and pid == p_owner) or ("a player would mill" in p_ol):
						amount *= 2
		for i in range(amount):
			if lib.is_empty(): break
			var top_card: Node3D = lib.pop_back()
			if pid == engine.local_player_id:
				engine.player_libraries.get(pid, []).erase(top_card)
			if is_instance_valid(top_card):
				if top_card.has_method("make_active"): top_card.make_active(top_card.card_data)
				engine.connect_card_signals(top_card)
				engine._on_card_to_graveyard(top_card)
		if engine.zone_manager:
			engine.zone_manager.update_zone_counters()

static func _handle_connive(c: String, source: Node3D, target: Variant, engine: Node, owner_id: int, on_done: Callable = Callable()) -> void:
	if not engine:
		if on_done.is_valid(): on_done.call(false)
		return
	var conniver: Node3D = null
	if target is Node3D and is_instance_valid(target):
		conniver = target as Node3D
	elif source != null and is_instance_valid(source):
		conniver = source
	if conniver == null or not is_instance_valid(conniver):
		if on_done.is_valid(): on_done.call(false)
		return
	var n_val := 1
	if "connive x" in c:
		n_val = _extract_dynamic_amount(c, "connive ", source, target, engine, owner_id)
	else:
		var c_rx := MagicRules.rx("connives?\\s+(\\d+)")
		var cm := c_rx.search(c)
		if cm:
			n_val = cm.get_string(1).to_int()
	if n_val <= 0:
		# CR 701.50e: If a permanent would connive 0, no connive event occurs
		if on_done.is_valid(): on_done.call(true)
		return
	var ctrl_id: int = engine.get_card_controller_id(conniver)
	if engine.zone_manager:
		for _di in range(n_val):
			if ctrl_id == engine.local_player_id:
				engine.zone_manager.draw_card()
			else:
				engine.zone_manager.draw_opponent_card(ctrl_id)
	var conn_id := conniver.get_instance_id()
	_handle_discard("discard %d" % n_val, ctrl_id, engine, ctrl_id, func(_did_disc: bool):
		var nl_cnt: int = int(engine.get_meta("last_discarded_nonland_count")) if engine.has_meta("last_discarded_nonland_count") else 0
		var c_ref := instance_from_id(conn_id) as Node3D
		if c_ref != null and is_instance_valid(c_ref):
			if nl_cnt > 0 and bool(c_ref.get("is_on_battlefield")) and c_ref.has_method("modify_counters"):
				c_ref.modify_counters(nl_cnt)
			if engine.has_method("check_and_queue_triggers"):
				engine.check_and_queue_triggers("CONNIVE", c_ref, ctrl_id)
			engine.run_state_based_actions()
		if on_done.is_valid(): on_done.call(true)
	)

static func _handle_discard(c: String, target: Variant, engine: Node, owner_id: int, on_done: Callable = Callable()) -> void:
	if not engine:
		if on_done.is_valid(): on_done.call(false)
		return
	var discard_whole_hand := ("their hand" in c or "his or her hand" in c or "your hand" in c)
	var amount := 0 if discard_whole_hand else _extract_number(c, "discard ")
	var is_random := "at random" in c
	var target_pids: Array[int] = []
	var apnap_d: Array[int] = engine.get_apnap_player_order(true) if engine.has_method("get_apnap_player_order") else [1, 2, 3, 4]
	if "each opponent" in c:
		for pid in apnap_d:
			if pid != owner_id and int(engine.player_life.get(pid, 0)) > 0:
				target_pids.append(pid)
	elif "each player" in c:
		for pid in apnap_d:
			if int(engine.player_life.get(pid, 0)) > 0:
				target_pids.append(pid)
	elif "target " in c and target is int:
		target_pids.append(int(target))
	else:
		target_pids.append(owner_id)

	var disc_by_pid: Dictionary = {}
	var max_disc := 0
	var nonland_disc := 0
	engine.set_meta("last_discarded_nonland_count", 0)
	engine.set_meta("last_discard_players", target_pids.duplicate())
	var did_any_discard := false
	var waiting_human_discard := false
	var human_will_choose: bool = (not is_random) and (engine.local_player_id in target_pids) and (engine.hand_cards.size() > (engine.hand_cards.size() if discard_whole_hand else mini(amount, engine.hand_cards.size())))
	var deferred_ai_discards: Array[Dictionary] = []
	var flush_deferred_ai := func():
		for d_item in deferred_ai_discards:
			var d_pid: int = int(d_item["pid"])
			var d_arr: Array = engine.player_hands.get(d_pid, [])
			var d_card: Node3D = d_item["card"]
			if is_instance_valid(d_card):
				d_arr.erase(d_card)
				if d_card.has_method("make_active"): d_card.make_active(d_card.card_data)
				if engine.has_method("handle_discard_with_madness"):
					engine.handle_discard_with_madness(d_card, d_pid)
				else:
					engine._on_card_to_graveyard(d_card)
				if engine.has_method("check_and_queue_triggers"): engine.check_and_queue_triggers("DISCARD", d_card, d_pid)
			engine.zone_manager.update_opponent_hand_positions(d_pid, true)
	for pid in target_pids:
		var hand_arr: Array = engine.hand_cards if pid == engine.local_player_id else engine.player_hands.get(pid, [])
		var count: int = hand_arr.size() if discard_whole_hand else mini(amount, hand_arr.size())
		disc_by_pid[pid] = count
		max_disc = maxi(max_disc, count)
		if hand_arr.is_empty(): continue
		if is_random:
			did_any_discard = true
			for i in range(count):
				if hand_arr.is_empty(): break
				var idx := randi() % hand_arr.size()
				var card_to_discard: Node3D = hand_arr[idx]
				hand_arr.remove_at(idx)
				if pid == engine.local_player_id:
					engine.player_hands.get(pid, []).erase(card_to_discard)
					engine.zone_manager.update_hand_positions(true)
				else:
					if card_to_discard.has_method("make_active"): card_to_discard.make_active(card_to_discard.card_data)
					engine.zone_manager.update_opponent_hand_positions(pid, true)
				if not MagicRules.is_land(card_to_discard.card_data): nonland_disc += 1
				engine._on_card_to_graveyard(card_to_discard)
				if engine.has_method("check_and_queue_triggers"): engine.check_and_queue_triggers("DISCARD", card_to_discard, pid)
		elif pid == engine.local_player_id:
			if hand_arr.size() <= count:
				did_any_discard = true
				for i in range(count):
					if hand_arr.is_empty(): break
					var card_to_discard: Node3D = hand_arr.pop_back()
					if not MagicRules.is_land(card_to_discard.card_data): nonland_disc += 1
					engine.player_hands.get(pid, []).erase(card_to_discard)
					engine._on_card_to_graveyard(card_to_discard)
					if engine.has_method("check_and_queue_triggers"): engine.check_and_queue_triggers("DISCARD", card_to_discard, pid)
				engine.zone_manager.update_hand_positions(true)
			else:
				waiting_human_discard = true
				engine.hud_manager.open_discard_choice(count, func(res = true):
					flush_deferred_ai.call()
					if on_done.is_valid(): on_done.call(res)
				)
		else:
			did_any_discard = true
			var ai_picks: Array[Node3D] = []
			var pool_copy: Array = hand_arr.duplicate()
			for i in range(count):
				if pool_copy.is_empty(): break
				var best_card: Node3D = pool_copy[0]
				var best_score := -999
				for cand in pool_copy:
					var is_l := MagicRules.is_land(cand.card_data)
					var cmc := int(cand.card_data.get("cmc", 0))
					var score := 10 if is_l else cmc
					if score > best_score:
						best_score = score
						best_card = cand
				pool_copy.erase(best_card)
				ai_picks.append(best_card)
			if human_will_choose:
				for best_card in ai_picks:
					if not MagicRules.is_land(best_card.card_data): nonland_disc += 1
					deferred_ai_discards.append({"pid": pid, "card": best_card})
			else:
				for best_card in ai_picks:
					hand_arr.erase(best_card)
					if best_card.has_method("make_active"): best_card.make_active(best_card.card_data)
					if not MagicRules.is_land(best_card.card_data): nonland_disc += 1
					if engine.has_method("handle_discard_with_madness"):
						engine.handle_discard_with_madness(best_card, pid)
					else:
						engine._on_card_to_graveyard(best_card)
					if engine.has_method("check_and_queue_triggers"): engine.check_and_queue_triggers("DISCARD", best_card, pid)
				engine.zone_manager.update_opponent_hand_positions(pid, true)
	engine.set_meta("last_discarded_nonland_count", nonland_disc)
	engine.set_meta("last_discarded_max", max_disc)
	engine.set_meta("last_discarded_by_pid", disc_by_pid)
	if not waiting_human_discard and on_done.is_valid():
		on_done.call(did_any_discard)

static func _apply_noncombat_damage_modifiers(base_amount: int, source_controller_id: int, target_owner_id: int, target_is_permanent: bool, engine: Node) -> int:
	if base_amount <= 0 or engine == null:
		return base_amount
	var amt := base_amount
	var plus_rx := MagicRules.rx("plus\\s+(\\d+)")
	for perm in engine.battlefield_lands + engine.battlefield_non_lands:
		if not is_instance_valid(perm) or not perm.is_on_battlefield:
			continue
		var perm_ctrl: int = engine.get_card_owner_id(perm)
		var oracle := str(MagicRules.get_card_attribute(perm.card_data, "oracle_text", "")).to_lower()
		for line in oracle.split("\n"):
			if not ("would deal" in line and "damage" in line and "instead" in line):
				continue
			if "source you control" in line and perm_ctrl != source_controller_id:
				continue
			if "to an opponent or a permanent an opponent controls" in line:
				if target_owner_id == perm_ctrl:
					continue
			elif "to an opponent" in line and not ("permanent" in line):
				if target_is_permanent or target_owner_id == perm_ctrl:
					continue
			if "plus x, where x is" in line and "'s power" in line:
				var p_pow: int = maxi(0, int(perm.dynamic_power)) if "dynamic_power" in perm else 0
				amt += p_pow
			else:
				var pm := plus_rx.search(line)
				if pm:
					amt += pm.get_string(1).to_int()
			if "double that damage" in line or "twice that much damage" in line:
				amt *= 2
			elif "triple that damage" in line:
				amt *= 3
	return amt

static func _handle_damage(c: String, source: Node3D, target: Variant, engine: Node, owner_id: int) -> void:
	var dmg_source: Node3D = source
	var dmg_target: Variant = target
	var is_multi_div_dmg: bool = ("divided as you choose" in c) or (source != null and is_instance_valid(source) and source.has_meta("target_divisions"))
	if target is Array and (target as Array).size() >= 2 and not is_multi_div_dmg:
		var t_arr_d: Array = target as Array
		if t_arr_d[0] is Node3D and is_instance_valid(t_arr_d[0]):
			dmg_source = t_arr_d[0] as Node3D
		dmg_target = t_arr_d[1]
		source = dmg_source
		target = dmg_target
	var amount := _extract_dynamic_amount(c, "deals ", source, target, engine, owner_id)
	if ("equal to its power" in c or "equal to that creature's power" in c) and source != null and is_instance_valid(source) and "dynamic_power" in source:
		amount = maxi(0, int(source.dynamic_power))
	var has_deathtouch: bool = source != null and source.has_method("has_keyword") and bool(source.has_keyword("deathtouch"))
	var has_lifelink: bool = source != null and source.has_method("has_keyword") and bool(source.has_keyword("lifelink"))
	var total_dealt := 0

	var src_ol_d := str(MagicRules.get_card_attribute(source.card_data, "oracle_text", "")).to_lower() if source != null else ""
	var has_infect: bool = (source != null and source.has_method("has_keyword") and bool(source.has_keyword("infect"))) or ("infect" in src_ol_d)
	var has_wither: bool = has_infect or (source != null and source.has_method("has_keyword") and bool(source.has_keyword("wither"))) or ("wither" in src_ol_d)
	var did_sweep := false
	if "each creature" in c or "all creatures" in c or "each planeswalker" in c or "all planeswalkers" in c:
		did_sweep = true
		for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
			if MagicRules.has_protection_from(n, source) and not MagicRules.is_damage_unpreventable(source, engine): continue
			var tgt_owner: int = engine.get_card_owner_id(n) if engine else -1
			var final_amt := _apply_noncombat_damage_modifiers(amount, owner_id, tgt_owner, true, engine)
			if MagicRules.is_planeswalker(n.card_data) or MagicRules.is_battle(n.card_data):
				if n.has_method("modify_named_counter"):
					n.modify_named_counter("defense" if MagicRules.is_battle(n.card_data) else "loyalty", -final_amt)
				_emit_damage(engine, source, n, final_amt)
				total_dealt += final_amt
			elif "marked_damage" in n:
				if has_wither and n.has_method("modify_counters"):
					n.modify_counters(-final_amt)
				else:
					n.marked_damage += final_amt
				if has_deathtouch: n.has_deathtouch_damage = true
				n.refresh_visual_status()
				_emit_damage(engine, source, n, final_amt)
				total_dealt += final_amt
	if "that much damage" in c and engine and engine.has_meta("last_combat_damage_amount"):
		amount = int(engine.get_meta("last_combat_damage_amount"))
	if "each other opponent" in c or "each other player" in c:
		did_sweep = true
		var excl_pid: int = int(engine.get_meta("last_combat_damage_player_id")) if (engine and engine.has_meta("last_combat_damage_player_id")) else -1
		for pid in [1, 2, 3, 4]:
			if engine and engine.is_player_eliminated(pid): continue
			if pid == excl_pid: continue
			if "each other opponent" in c and pid == owner_id: continue
			var final_amt := _apply_noncombat_damage_modifiers(amount, owner_id, pid, false, engine)
			if has_infect:
				engine.modify_player_counter(pid, "poison", final_amt)
			else:
				engine.modify_life(pid, -final_amt)
			_emit_damage(engine, source, pid, final_amt)
			total_dealt += final_amt
	elif "each opponent" in c or "each player" in c:
		did_sweep = true
		for pid in _resolve_affected_players(c, engine, owner_id, target):
			if engine:
				var final_amt := _apply_noncombat_damage_modifiers(amount, owner_id, pid, false, engine)
				if has_infect:
					engine.modify_player_counter(pid, "poison", final_amt)
				else:
					engine.modify_life(pid, -final_amt)
				_emit_damage(engine, source, pid, final_amt)
				total_dealt += final_amt
	if did_sweep:
		pass
	elif target is Array and not (target as Array).is_empty():
		var dt_arr: Array = target as Array
		var divs: Array = source.get_meta("target_divisions") if (source != null and is_instance_valid(source) and source.has_meta("target_divisions") and source.get_meta("target_divisions") is Array) else []
		for d_idx in range(dt_arr.size()):
			var d_tgt: Variant = dt_arr[d_idx]
			var sub_amt: int = int(divs[d_idx]) if d_idx < divs.size() else (int(amount / dt_arr.size()) + (1 if d_idx < (amount % dt_arr.size()) else 0))
			if sub_amt <= 0: continue
			if d_tgt is Node3D and is_instance_valid(d_tgt):
				var t_node_d := d_tgt as Node3D
				var tgt_owner_d: int = engine.get_card_owner_id(t_node_d) if engine else -1
				var final_amt_d := _apply_noncombat_damage_modifiers(sub_amt, owner_id, tgt_owner_d, true, engine)
				if MagicRules.has_protection_from(t_node_d, source) and not MagicRules.is_damage_unpreventable(source, engine):
					pass
				elif MagicRules.is_planeswalker(t_node_d.card_data) or MagicRules.is_battle(t_node_d.card_data):
					if t_node_d.has_method("modify_named_counter"):
						t_node_d.modify_named_counter("defense" if MagicRules.is_battle(t_node_d.card_data) else "loyalty", -final_amt_d)
					_emit_damage(engine, source, t_node_d, final_amt_d)
					total_dealt += final_amt_d
				elif "marked_damage" in t_node_d:
					if has_wither and t_node_d.has_method("modify_counters"):
						t_node_d.modify_counters(-final_amt_d)
					else:
						t_node_d.marked_damage += final_amt_d
					if has_deathtouch: t_node_d.has_deathtouch_damage = true
					t_node_d.refresh_visual_status()
					_emit_damage(engine, source, t_node_d, final_amt_d)
					total_dealt += final_amt_d
			elif d_tgt is int and engine:
				var tgt_pid_d := int(d_tgt)
				var final_amt_p := _apply_noncombat_damage_modifiers(sub_amt, owner_id, tgt_pid_d, false, engine)
				if has_infect:
					engine.modify_player_counter(tgt_pid_d, "poison", final_amt_p)
				else:
					engine.modify_life(tgt_pid_d, -final_amt_p)
				_emit_damage(engine, source, tgt_pid_d, final_amt_p)
				total_dealt += final_amt_p
	elif target is Node3D and is_instance_valid(target):
		var t_node := target as Node3D
		var tgt_owner: int = engine.get_card_owner_id(t_node) if engine else -1
		var final_amt := _apply_noncombat_damage_modifiers(amount, owner_id, tgt_owner, true, engine)
		if MagicRules.has_protection_from(t_node, source) and not MagicRules.is_damage_unpreventable(source, engine):
			pass
		elif MagicRules.is_planeswalker(t_node.card_data) or MagicRules.is_battle(t_node.card_data):
			if t_node.has_method("modify_named_counter"):
				t_node.modify_named_counter("defense" if MagicRules.is_battle(t_node.card_data) else "loyalty", -final_amt)
			_emit_damage(engine, source, t_node, final_amt)
			total_dealt += final_amt
		elif "marked_damage" in t_node:
			if has_wither and t_node.has_method("modify_counters"):
				t_node.modify_counters(-final_amt)
			else:
				t_node.marked_damage += final_amt
			if has_deathtouch: t_node.has_deathtouch_damage = true
			t_node.refresh_visual_status()
			_emit_damage(engine, source, t_node, final_amt)
			total_dealt += final_amt
	elif target is int and engine:
		var tgt_pid := int(target)
		var final_amt := _apply_noncombat_damage_modifiers(amount, owner_id, tgt_pid, false, engine)
		if has_infect:
			engine.modify_player_counter(tgt_pid, "poison", final_amt)
		else:
			engine.modify_life(tgt_pid, -final_amt)
		_emit_damage(engine, source, tgt_pid, final_amt)
		total_dealt += final_amt
	elif engine:
		var opp_id: int = (owner_id % 4) + 1
		var final_amt := _apply_noncombat_damage_modifiers(amount, owner_id, opp_id, false, engine)
		engine.modify_life(opp_id, -final_amt)
		total_dealt += final_amt

	if has_lifelink and total_dealt > 0 and engine:
		engine.modify_life(owner_id, total_dealt)

static func _handle_life(c: String, engine: Node, owner_id: int, target: Variant) -> void:
	if not engine: return
	var is_loss := ("lose " in c or "loses " in c or "pay " in c)
	var prefix := "pay " if "pay " in c else ("loses " if "loses " in c else ("lose " if "lose " in c else ("gains " if "gains " in c else "gain ")))
	var amount := _extract_dynamic_amount(c, prefix, null, target, engine, owner_id)
	var delta := -amount if is_loss else amount
	for pid in _resolve_affected_players(c, engine, owner_id, target):
		engine.modify_life(pid, delta)

static func _handle_temp_pt(c: String, source: Node3D, target: Variant, engine: Node, owner_id: int) -> void:
	if "difference between its power and toughness" in c and "+x/+x" in c:
		for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
			if "temp_power_modifier" in n:
				var cur_p: int = int(n.dynamic_power) if "dynamic_power" in n else 0
				var cur_t: int = int(n.dynamic_toughness) if "dynamic_toughness" in n else 0
				var diff: int = absi(cur_p - cur_t)
				n.temp_power_modifier += diff
				n.temp_toughness_modifier += diff
				n.refresh_visual_status()
		return
	var m := _PT_REGEX.search(c)
	if not m: return
	var p_mod := m.get_string(1).to_int()
	var t_mod := m.get_string(2).to_int()
	for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
		if "temp_power_modifier" in n:
			n.temp_power_modifier += p_mod
			n.temp_toughness_modifier += t_mod
			n.refresh_visual_status()

static func _handle_counters(c: String, source: Node3D, target: Variant, engine: Node, owner_id: int) -> void:
	_ensure_regex()
	var is_remove := "remove " in c
	var is_double := "double " in c and "counter" in c
	var amount := 1
	if is_remove:
		amount = -_extract_number(c, "remove ")
	elif "distribute " in c:
		amount = _extract_number(c, "distribute ")
	elif "get " in c:
		amount = _extract_number(c, "get ")
	elif "gets " in c:
		amount = _extract_number(c, "gets ")
	else:
		amount = _extract_dynamic_amount(c, "put ", source, target, engine, owner_id)

	var c_type := ""
	if "{e}" in c:
		c_type = "energy"
		var e_cnt := c.count("{e}")
		if e_cnt > 0:
			amount = -e_cnt if is_remove else e_cnt
	elif "+1/+1 counter" in c:
		c_type = "+1/+1"
	elif "-1/-1 counter" in c:
		c_type = "-1/-1"
	else:
		var cm := _ANY_COUNTER_REGEX.search(c)
		if cm:
			c_type = cm.get_string(1).strip_edges().to_lower()
	if c_type.is_empty():
		return

	# Player counters ("you get", "target player gets", "remove ... from target player")
	var is_player_counter := ("{e}" in c or c_type in ["energy", "poison", "experience", "rad"] or "get " in c or "gets " in c or "target player" in c or "each player" in c or "target opponent" in c or "each opponent" in c or "from you" in c) and not ("creature" in c or "permanent" in c or "artifact" in c or "planeswalker" in c)
	if is_player_counter and engine:
		for pid in _resolve_affected_players(c, engine, owner_id, target):
			if is_double:
				var cur_pc: int = int(engine.player_counters.get(pid, {}).get(c_type, 0))
				if cur_pc > 0: engine.modify_player_counter(pid, c_type, cur_pc)
			else:
				engine.modify_player_counter(pid, c_type, amount)
		return

	if target is Array and not (target as Array).is_empty() and ("distribute " in c or (source != null and is_instance_valid(source) and source.has_meta("target_divisions"))):
		var ct_arr: Array = target as Array
		var c_divs: Array = source.get_meta("target_divisions") if (source != null and is_instance_valid(source) and source.has_meta("target_divisions") and source.get_meta("target_divisions") is Array) else []
		for c_idx in range(ct_arr.size()):
			if not (ct_arr[c_idx] is Node3D) or not is_instance_valid(ct_arr[c_idx]): continue
			var cn: Node3D = ct_arr[c_idx] as Node3D
			var c_sub: int = int(c_divs[c_idx]) if c_idx < c_divs.size() else (int(amount / ct_arr.size()) + (1 if c_idx < (amount % ct_arr.size()) else 0))
			if c_sub <= 0: continue
			if c_type == "+1/+1" or c_type == "-1/-1":
				var raw_dc: int = (-c_sub if c_type == "-1/-1" else c_sub)
				var deltac: int = RulesReplacementAndStatic.apply_counter_replacements(cn, c_type, raw_dc, engine) if raw_dc > 0 else raw_dc
				if deltac != 0 and cn.has_method("modify_counters"): cn.modify_counters(deltac)
			elif cn.has_method("modify_named_counter"):
				var nd_c: int = RulesReplacementAndStatic.apply_counter_replacements(cn, c_type, c_sub, engine)
				if nd_c != 0: cn.modify_named_counter(c_type, nd_c)
		return

	for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
		if c_type == "+1/+1" or c_type == "-1/-1":
			var raw_d: int = (-amount if c_type == "-1/-1" else amount)
			if is_double and "counter_amount" in n:
				raw_d = int(n.counter_amount)
			var delta: int = RulesReplacementAndStatic.apply_counter_replacements(n, c_type, raw_d, engine) if raw_d > 0 else raw_d
			if delta != 0 and n.has_method("modify_counters"):
				n.modify_counters(delta)
		else:
			var raw_nd: int = amount
			if is_double and n.has_method("get_named_counter"):
				raw_nd = n.get_named_counter(c_type)
			var n_delta: int = RulesReplacementAndStatic.apply_counter_replacements(n, c_type, raw_nd, engine) if raw_nd > 0 else raw_nd
			if n_delta != 0 and n.has_method("modify_named_counter"):
				var prev_n: int = n.get_named_counter(c_type) if n.has_method("get_named_counter") else 0
				n.modify_named_counter(c_type, n_delta)
				if n_delta > 0 and engine and engine.has_method("check_and_queue_triggers"):
					var new_n: int = n.get_named_counter(c_type) if n.has_method("get_named_counter") else (prev_n + n_delta)
					engine.set_meta("last_counter_added_type", c_type)
					engine.set_meta("last_counter_added_prev", prev_n)
					engine.set_meta("last_counter_added_total", new_n)
					engine.check_and_queue_triggers("COUNTER_ADDED", n, owner_id)

static func _handle_type_and_color_shift(c: String, source: Node3D, target: Variant, engine: Node, owner_id: int) -> void:
	var is_eot := "until end of turn" in c
	var add_types := "in addition to" in c
	var lose_others := "loses all other creature types" in c or (not add_types and not ("in addition" in c))
	var mtg_cols := ["white", "blue", "black", "red", "green"]
	var new_cols: Array[String] = []
	for col_w in mtg_cols:
		if col_w in c: new_cols.append(col_w)
	var is_colorless := "colorless" in c
	var known_subs := ["zombie", "orc", "goblin", "elk", "frog", "treefolk", "human", "soldier", "warrior", "wizard", "angel", "demon", "dragon", "vampire", "spirit", "beast", "bird", "cat", "dog", "rat", "wolf", "sliver", "elf", "merfolk", "artifact", "enchantment"]
	var found_subs: Array[String] = []
	for ks in known_subs:
		if (" " + ks + " ") in (" " + c.replace(".", " ").replace(",", " ") + " "):
			found_subs.append(ks.capitalize())
	for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
		if is_colorless:
			n.set_meta("temp_color_replace" if is_eot else "perm_color_replace", ["colorless"])
		elif not new_cols.is_empty():
			var mk := ("temp_added_colors" if add_types else "temp_color_replace") if is_eot else ("perm_added_colors" if add_types else "perm_color_replace")
			n.set_meta(mk, new_cols)
		if not found_subs.is_empty():
			if lose_others:
				n.set_meta("temp_type_replace" if is_eot else "perm_type_replace", " ".join(found_subs))
			else:
				var tm := "temp_added_types" if is_eot else "perm_added_types"
				var cur_a: Array = n.get_meta(tm) if (n.has_meta(tm) and n.get_meta(tm) is Array) else []
				for fs in found_subs:
					if not (fs in cur_a): cur_a.append(fs)
				n.set_meta(tm, cur_a)
	if engine and engine.has_method("run_state_based_actions"):
		engine.run_state_based_actions()

static func _handle_amass(c: String, engine: Node, owner_id: int) -> void:
	if not engine: return
	var am_rx := MagicRules.rx("amass\\s+(?:([a-z]+)\\s+)?(\\d+|x)")
	var m := am_rx.search(c)
	if not m: return
	var raw_sub := m.get_string(1).strip_edges().to_lower()
	var sub_cap := "Zombie"
	if not raw_sub.is_empty():
		sub_cap = raw_sub.trim_suffix("s").capitalize()
		if raw_sub == "zombies": sub_cap = "Zombie"
		elif raw_sub == "elves": sub_cap = "Elf"
	var amt := m.get_string(2).to_int() if m.get_string(2).is_valid_int() else 1
	if amt <= 0: return
	var army_node: Node3D = null
	for p in engine.battlefield_non_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if engine.get_card_controller_id(p) != owner_id: continue
		var tl_p := MagicRules.get_effective_type_line(p.card_data, 0, p).to_lower()
		if "army" in tl_p or MagicRules.has_changeling(p.card_data, 0, p):
			army_node = p
			break
	var spawned_fresh := false
	if army_node == null and engine.has_method("_spawn_single_token_instance"):
		var tok_dict := {
			"name": "%s Army" % sub_cap,
			"expected_token_name": "%s army" % sub_cap.to_lower(),
			"type_line": "Token Creature — %s Army" % sub_cap,
			"power": "0",
			"toughness": "0",
			"colors": ["B"],
			"oracle_text": "",
			"starting_plus_counters": amt,
			"query": "t:%s t:army t:token -is:dfc" % sub_cap.to_lower()
		}
		army_node = engine._spawn_single_token_instance(tok_dict, owner_id)
		spawned_fresh = true
		var eb_ar: Node = engine.get_node_or_null("/root/EventBus") if (engine and engine.is_inside_tree()) else null
		if eb_ar: eb_ar.notify_etb(army_node, "Token")
		engine.check_and_queue_triggers("ETB", army_node)
		engine.zone_manager.update_battlefield_positions(true)
	if army_node != null and is_instance_valid(army_node):
		if not spawned_fresh:
			var eff_amt := RulesReplacementAndStatic.apply_counter_replacements(army_node, "+1/+1", amt, engine)
			if army_node.has_method("modify_counters") and eff_amt > 0:
				army_node.modify_counters(eff_amt)
		var cur_added: Array = army_node.get_meta("perm_added_types") if (army_node.has_meta("perm_added_types") and army_node.get_meta("perm_added_types") is Array) else []
		if not (sub_cap in cur_added):
			cur_added.append(sub_cap)
			army_node.set_meta("perm_added_types", cur_added)
		if army_node.has_method("refresh_visual_status"):
			army_node.refresh_visual_status()

static func _handle_create_tokens(c: String, engine: Node, owner_id: int = 1, target: Variant = null) -> void:
	if not engine or not engine.has_method("_spawn_new_token"): return
	var amount := _extract_number(c, "creates " if "creates " in c else "create ")
	if "for each opponent" in c and ("dealt damage this turn" in c or "lost life this turn" in c):
		var dmg_map: Dictionary = engine.get("players_damaged_this_turn") if "players_damaged_this_turn" in engine else {}
		var opp_cnt := 0
		for pid in [1, 2, 3, 4]:
			if pid != owner_id and bool(dmg_map.get(pid, false)):
				opp_cnt += 1
		amount = opp_cnt
	elif "for each player" in c and "dealt damage this turn" in c:
		var dmg_map2: Dictionary = engine.get("players_damaged_this_turn") if "players_damaged_this_turn" in engine else {}
		var p_cnt := 0
		for pid in [1, 2, 3, 4]:
			if bool(dmg_map2.get(pid, false)):
				p_cnt += 1
		amount = p_cnt
	if amount <= 0:
		return
	var tok_pids: Array[int] = [owner_id]
	if "its controller" in c or "that creature's controller" in c or "that permanent's controller" in c or "that spell's controller" in c:
		var ctrl_pid: int = int(engine.get_meta("last_target_controller_id")) if engine.has_meta("last_target_controller_id") else -1
		if ctrl_pid <= 0 and target is Node3D and is_instance_valid(target):
			ctrl_pid = engine.get_card_controller_id(target)
		elif ctrl_pid <= 0 and target is int and int(target) > 0:
			ctrl_pid = int(target)
		if ctrl_pid > 0:
			tok_pids = [ctrl_pid]
	elif ("target opponent creates" in c or "target player creates" in c) and target is int and int(target) > 0:
		tok_pids = [int(target)]
	elif "each opponent creates" in c:
		tok_pids = []
		for op in [1, 2, 3, 4]:
			if op != owner_id and int(engine.player_life.get(op, 0)) > 0:
				tok_pids.append(op)
	var artifact_presets := {"treasure": "Treasure", "clue": "Clue", "food": "Food", "blood": "Blood", "map": "Map", "powerstone": "Powerstone"}
	for key in artifact_presets.keys():
		if key in c:
			var target_name: String = artifact_presets[key]
			for t in engine.COMMON_TOKENS:
				if t["name"] == target_name:
					var tok_data: Dictionary = t.duplicate(true)
					if "tapped" in c and not ("untapped" in c):
						tok_data["etb_tapped"] = true
					for p_dest in tok_pids:
						for i in range(amount): engine._spawn_new_token(tok_data, 1, p_dest)
					return

	var m := _TOKEN_PT_REGEX.search(c)
	if m:
		var pow_str := m.get_string(1)
		var tou_str := m.get_string(2)
		if pow_str == "x" or tou_str == "x":
			var x_pt := 0
			if "mana value" in c and target is Node3D and is_instance_valid(target):
				x_pt = int(target.card_data.get("cmc", 0))
			elif "cards in your hand" in c and engine:
				x_pt = engine.hand_cards.size() if owner_id == engine.local_player_id else (engine.player_hands.get(owner_id, []) as Array).size()
			elif "your life" in c and engine:
				x_pt = maxi(0, int(engine.player_life.get(owner_id, 0)))
			if pow_str == "x": pow_str = str(x_pt)
			if tou_str == "x": tou_str = str(x_pt)
		var raw_desc := m.get_string(3).strip_edges().to_lower()
		var color_map := {"white": "w", "blue": "u", "black": "b", "red": "r", "green": "g", "colorless": "c"}
		var extra_types := ["artifact", "enchantment", "legendary", "snow"]
		var colors_found: Array[String] = []
		var extras_found: Array[String] = []
		var subtypes: Array[String] = []
		for w in raw_desc.split(" ", false):
			if w == "and": continue
			elif color_map.has(w):
				colors_found.append(color_map[w])
			elif w in extra_types:
				extras_found.append(w)
			else:
				subtypes.append(w.capitalize())

		var subtype_str := " ".join(subtypes) if not subtypes.is_empty() else "Creature"
		var query_parts: Array[String] = []
		for st in subtypes: query_parts.append("t:" + st.to_lower())
		for et in extras_found: query_parts.append("t:" + et)
		for col in colors_found:
			if col != "c": query_parts.append("c:" + col)
		query_parts.append("t:token")
		query_parts.append("pow=" + pow_str)
		query_parts.append("tou=" + tou_str)
		if "flying" in c: query_parts.append("o:flying")
		query_parts.append("-is:dfc")

		var tok_oracle_parts: Array[String] = []
		if "flying" in c: tok_oracle_parts.append("Flying")
		var q_start := c.find("\"")
		if q_start != -1:
			var q_end := c.find("\"", q_start + 1)
			if q_end != -1:
				var q_txt := c.substr(q_start + 1, q_end - q_start - 1).strip_edges()
				if not q_txt.is_empty():
					q_txt = q_txt.substr(0, 1).to_upper() + q_txt.substr(1)
				tok_oracle_parts.append(q_txt)
		var tok_oracle := "\n".join(tok_oracle_parts)
		var extra_tl := (" ".join(extras_found).capitalize() + " ") if not extras_found.is_empty() else ""
		var tok_display_name := "%s/%s %s" % [pow_str, tou_str, subtype_str]
		var named_rx := MagicRules.rx("\\bnamed\\s+([a-z0-9'\\-\\s]+?)(?:\\s+with\\b|\\.|,|$)")
		var named_m := named_rx.search(c)
		if named_m:
			var n_words: Array[String] = []
			for nw in named_m.get_string(1).strip_edges().split(" ", false):
				n_words.append(nw.capitalize())
			if not n_words.is_empty():
				tok_display_name = " ".join(n_words)
		var exp_tok_name := " ".join(named_m.get_string(1).strip_edges().split(" ", false)).to_lower() if named_m else subtype_str.to_lower()
		var token_dict := {
			"name": tok_display_name,
			"expected_token_name": exp_tok_name,
			"type_line": "Token %sCreature — %s" % [extra_tl, subtype_str],
			"power": pow_str,
			"toughness": tou_str,
			"oracle_text": tok_oracle,
			"etb_tapped": ("tapped" in c and not ("untapped" in c)),
			"etb_attacking": ("tapped and attacking" in c or "attacking" in c),
			"query": " ".join(query_parts)
		}
		for p_dest in tok_pids:
			for i in range(amount): engine._spawn_new_token(token_dict, 1, p_dest)
	elif "token" in c:
		var c_q := c.replace("“", "\"").replace("”", "\"")
		var named_rx2 := MagicRules.rx("\\bnamed\\s+([a-z0-9'\\-\\s]+?)(?:\\s+with\\b|\\.|,|$)")
		var named_m2 := named_rx2.search(c_q)
		var tok_name2 := "Token"
		var exp_name2 := ""
		if named_m2:
			var nw2: Array[String] = []
			for w in named_m2.get_string(1).strip_edges().split(" ", false):
				nw2.append(w.capitalize())
			if not nw2.is_empty():
				tok_name2 = " ".join(nw2)
				exp_name2 = tok_name2.to_lower()
		var card_types2: Array[String] = ["Token"]
		if "legendary" in c_q: card_types2.append("Legendary")
		if "snow" in c_q: card_types2.append("Snow")
		if "artifact" in c_q or "equipment" in c_q or "vehicle" in c_q: card_types2.append("Artifact")
		if "enchantment" in c_q or "aura" in c_q or "role" in c_q: card_types2.append("Enchantment")
		var subtypes2: Array[String] = []
		for st_cand in ["equipment", "aura", "vehicle", "shard", "junk", "gold", "lander", "role"]:
			if st_cand in c_q:
				subtypes2.append(st_cand.capitalize())
		if tok_name2 == "Token" and not subtypes2.is_empty():
			tok_name2 = subtypes2[0]
			exp_name2 = tok_name2.to_lower()
		var tl2 := " ".join(card_types2)
		if not subtypes2.is_empty():
			tl2 += " — " + " ".join(subtypes2)
		var or_parts2: Array[String] = []
		var q_s2 := c_q.find("\"")
		while q_s2 != -1:
			var q_e2 := c_q.find("\"", q_s2 + 1)
			if q_e2 == -1: break
			var q_t2 := c_q.substr(q_s2 + 1, q_e2 - q_s2 - 1).strip_edges()
			if not q_t2.is_empty():
				or_parts2.append(q_t2.substr(0, 1).to_upper() + q_t2.substr(1))
			q_s2 = c_q.find("\"", q_e2 + 1)
		var eq_rx := MagicRules.rx("\\bequip\\s+(\\{[^\\}]+\\}|\\d+)")
		var eq_m := eq_rx.search(c_q)
		if eq_m:
			var eq_cost := eq_m.get_string(1).to_upper()
			if not eq_cost.begins_with("{"): eq_cost = "{" + eq_cost + "}"
			var eq_line := "Equip " + eq_cost
			if not (eq_line in or_parts2): or_parts2.append(eq_line)
		var q_parts2: Array[String] = ["t:token"]
		for st2 in subtypes2: q_parts2.append("t:" + st2.to_lower())
		if "Artifact" in card_types2 and subtypes2.is_empty(): q_parts2.append("t:artifact")
		if "Enchantment" in card_types2 and subtypes2.is_empty(): q_parts2.append("t:enchantment")
		if not exp_name2.is_empty(): q_parts2.append('name:"%s"' % tok_name2)
		q_parts2.append("-is:dfc")
		var token_dict2 := {
			"name": tok_name2,
			"expected_token_name": exp_name2,
			"type_line": tl2,
			"oracle_text": "\n".join(or_parts2),
			"etb_tapped": ("tapped" in c_q and not ("untapped" in c_q)),
			"query": " ".join(q_parts2)
		}
		for p_dest in tok_pids:
			for i in range(amount): engine._spawn_new_token(token_dict2, 1, p_dest)

static func _handle_add_mana(clause: String, source: Node3D, engine: Node, owner_id: int = 1) -> void:
	var dest_pid: int = engine.get_card_controller_id(source) if (source != null and is_instance_valid(source)) else owner_id
	var lower := clause.to_lower()
	if dest_pid != engine.local_player_id:
		for m in _MANA_SYM_REGEX.search_all(clause.to_upper()):
			var col_o := m.get_string(1)
			if source: engine.spawn_mana_produced_animation(source, [col_o])
		return
	if "any color" in lower or "mana of any" in lower:
		engine.show_mana_choice_popup(source, ["W", "U", "B", "R", "G"])
		return
	var add_head: String = lower.split(".")[0]
	if " or " in add_head:
		var choice_cols: Array = []
		for m_or in _MANA_SYM_REGEX.search_all(add_head.to_upper()):
			var col_or := m_or.get_string(1)
			if col_or in ["W", "U", "B", "R", "G", "C"] and not (col_or in choice_cols):
				choice_cols.append(col_or)
		if choice_cols.size() >= 2:
			engine.show_mana_choice_popup(source, choice_cols)
			return
	for m in _MANA_SYM_REGEX.search_all(clause.to_upper()):
		var col := m.get_string(1)
		if engine.mana_pool.has(col):
			engine.mana_pool[col] += 1
			if source: engine.spawn_mana_produced_animation(source, [col])
	engine.update_mana_ui()

static func _resolve_affected_permanents(c: String, source: Node3D, target: Variant, engine: Node, owner_id: int) -> Array[Node3D]:
	var result: Array[Node3D] = []
	if not engine:
		if target is Node3D and is_instance_valid(target): result.append(target)
		elif source and is_instance_valid(source): result.append(source)
		return result

	var all_perms: Array = engine.battlefield_lands + engine.battlefield_non_lands
	var matched_group := false
	var include_pws: bool = ("planeswalker" in c)
	var opp_only: bool = ("opponents control" in c or "opponent controls" in c or "you don't control" in c or "they control" in c)
	var you_only: bool = ("you control" in c) and not opp_only
	if "creatures you control" in c or "each creature you control" in c or (you_only and ("all creatures" in c or "each creature" in c)):
		matched_group = true
		for p in all_perms:
			if not is_instance_valid(p): continue
			if engine.get_card_controller_id(p) != owner_id: continue
			if MagicRules.is_creature(p.card_data, 0, p) or (include_pws and MagicRules.is_planeswalker(p.card_data)):
				result.append(p)
	elif "creatures your opponents control" in c or "creatures you don't control" in c or "each creature your opponents control" in c or (opp_only and ("all creatures" in c or "each creature" in c or "each planeswalker" in c)):
		matched_group = true
		for p in all_perms:
			if not is_instance_valid(p): continue
			if engine.get_card_controller_id(p) == owner_id: continue
			if MagicRules.is_creature(p.card_data, 0, p) or (include_pws and MagicRules.is_planeswalker(p.card_data)):
				result.append(p)
	elif "all creatures" in c or "each creature" in c:
		matched_group = true
		for p in all_perms:
			if not is_instance_valid(p): continue
			if MagicRules.is_creature(p.card_data, 0, p) or (include_pws and MagicRules.is_planeswalker(p.card_data)):
				result.append(p)
	elif "each planeswalker" in c or "all planeswalkers" in c:
		matched_group = true
		for p in all_perms:
			if not is_instance_valid(p): continue
			if opp_only and engine.get_card_controller_id(p) == owner_id: continue
			if you_only and engine.get_card_controller_id(p) != owner_id: continue
			if MagicRules.is_planeswalker(p.card_data):
				result.append(p)
	elif "all artifacts" in c or "each artifact" in c:
		matched_group = true
		for p in all_perms:
			if is_instance_valid(p) and "artifact" in MagicRules.get_card_type_line(p.card_data).to_lower(): result.append(p)
	elif "all enchantments" in c or "each enchantment" in c:
		matched_group = true
		for p in all_perms:
			if is_instance_valid(p) and "enchantment" in MagicRules.get_card_type_line(p.card_data).to_lower(): result.append(p)
	elif "all permanents" in c or "all nonland permanents" in c:
		matched_group = true
		var skip_lands := "nonland" in c
		for p in all_perms:
			if is_instance_valid(p):
				if skip_lands and MagicRules.is_land(p.card_data): continue
				result.append(p)

	if not matched_group:
		var subj_c := ""
		for sep_c in [" get ", " gets ", " gain ", " gains ", " have ", " has ", " lose ", " loses "]:
			if sep_c in c:
				subj_c = c.substr(0, c.find(sep_c)).strip_edges()
				break
		if not subj_c.is_empty() and not ("target " in subj_c) and not ("this " in subj_c) and subj_c != "it" and subj_c != "that creature" and subj_c != "that permanent":
			for p in all_perms:
				if is_instance_valid(p) and ContinuousEffectsEngine._matches_anthem_subject(subj_c, p, source, owner_id):
					result.append(p)
			if not result.is_empty():
				matched_group = true
	if matched_group:
		if "without flying" in c:
			var no_fly: Array[Node3D] = []
			for p in result:
				if not (p.has_method("has_keyword") and bool(p.has_keyword("flying"))):
					no_fly.append(p)
			result = no_fly
		if ("chosen type" in c or "that type" in c) and engine:
			var ch_t: String = str(source.get_meta("chosen_creature_type")) if (source != null and is_instance_valid(source) and source.has_meta("chosen_creature_type")) else str(engine.get_meta("spell_chosen_creature_type") if engine.has_meta("spell_chosen_creature_type") else "")
			if not ch_t.is_empty():
				var ch_low := ch_t.to_lower()
				var is_neg := ("aren't of" in c or "not of" in c or "except" in c or "other than" in c)
				var ct_filtered: Array[Node3D] = []
				for p in result:
					var p_tl := MagicRules.get_card_type_line(p.card_data).to_lower()
					var has_t := ch_low in p_tl
					if (not has_t if is_neg else has_t):
						ct_filtered.append(p)
				result = ct_filtered
		if "with mana value " in c:
			var mv := _extract_number(c, "with mana value ")
			var filtered: Array[Node3D] = []
			for p in result:
				var p_mv := int(round(float(p.card_data.get("cmc", 0.0))))
				if "or less" in c and p_mv <= mv: filtered.append(p)
				elif ("or greater" in c or "or more" in c) and p_mv >= mv: filtered.append(p)
				elif not ("or less" in c or "or greater" in c or "or more" in c) and p_mv == mv: filtered.append(p)
			return filtered
		return result

	if target is Node3D and is_instance_valid(target): result.append(target)
	elif source and is_instance_valid(source):
		var src_name := str(source.card_data.get("name", "")).to_lower().split(" // ")[0].strip_edges()
		var src_short := src_name.split(",")[0].strip_edges() if "," in src_name else src_name
		var mentions_self := ("this " in c or "itself" in c or "on it" in c or "~" in c or (not src_name.is_empty() and src_name in c) or (src_short.length() >= 3 and src_short in c))
		if mentions_self or not ("target" in c):
			result.append(source)
	return result

static func _resolve_affected_players(c: String, _engine: Node, owner_id: int, target: Variant) -> Array[int]:
	var pids: Array[int] = []
	var is_living := func(p: int) -> bool:
		return _engine == null or int(_engine.player_life.get(p, 40)) > 0
	var apnap_all: Array[int] = _engine.get_apnap_player_order(true) if (_engine and _engine.has_method("get_apnap_player_order")) else [1, 2, 3, 4]
	if "each player" in c:
		for pid in apnap_all:
			if is_living.call(pid): pids.append(pid)
		return pids
	var includes_you: bool = ("you and " in c or "and you " in c or "you each" in c)
	if "each opponent" in c:
		for pid in apnap_all:
			if (pid != owner_id or includes_you) and is_living.call(pid): pids.append(pid)
		return pids
	if "that player" in c:
		var tp_id: int = -1
		if target is int and int(target) > 0:
			tp_id = int(target)
		elif target is Node3D and is_instance_valid(target) and _engine:
			tp_id = _engine.get_card_controller_id(target) if bool(target.get("is_on_battlefield")) else _engine.get_card_owner_id(target)
		elif _engine and _engine.has_meta("last_target_controller_id"):
			tp_id = int(_engine.get_meta("last_target_controller_id"))
		if tp_id > 0:
			if is_living.call(tp_id): pids.append(tp_id)
			return pids
	if "target opponent" in c or "target player" in c:
		var tgt_pid: int = int(target) if target is int else ((owner_id % 4) + 1)
		if includes_you and is_living.call(owner_id):
			pids.append(owner_id)
		if not (tgt_pid in pids) and is_living.call(tgt_pid):
			pids.append(tgt_pid)
		return pids
	if "its controller" in c or "that creature's controller" in c or "that permanent's controller" in c or "that spell's controller" in c:
		var ctrl_pid: int = -1
		if target is Node3D and is_instance_valid(target) and bool(target.get("is_on_battlefield")) and _engine:
			ctrl_pid = _engine.get_card_controller_id(target)
		elif _engine and _engine.has_meta("last_target_controller_id"):
			ctrl_pid = int(_engine.get_meta("last_target_controller_id"))
		elif target is Node3D and is_instance_valid(target) and target.has_meta("owner_id"):
			ctrl_pid = int(target.get_meta("owner_id"))
		if ctrl_pid > 0 and is_living.call(ctrl_pid):
			pids.append(ctrl_pid)
			return pids
	if "that player" in c or "they " in c:
		var t_p: int = -1
		if target is int and int(target) > 0:
			t_p = int(target)
		elif target is Node3D and is_instance_valid(target) and _engine:
			t_p = _engine.get_card_controller_id(target) if bool(target.get("is_on_battlefield")) else _engine.get_card_owner_id(target)
		elif _engine and _engine.has_meta("last_target_controller_id"):
			t_p = int(_engine.get_meta("last_target_controller_id"))
		if t_p > 0 and is_living.call(t_p):
			return [t_p]
	return [owner_id]

static func _extract_number(text: String, prefix: String) -> int:
	var idx := text.find(prefix)
	if idx == -1: return 1
	var sub := text.substr(idx + prefix.length()).strip_edges()
	var words := sub.split(" ")
	if words.size() == 0: return 1
	var num_str := words[0].strip_edges().trim_suffix(",").trim_suffix(".")
	match num_str:
		"a", "an", "one": return 1
		"two": return 2
		"three": return 3
		"four": return 4
		"five": return 5
		"six": return 6
		"seven": return 7
		"eight": return 8
		"nine": return 9
		"ten": return 10
		"twenty": return 20
		_:
			if num_str.is_valid_int(): return num_str.to_int()
	return 1

static func _evaluate_for_each_count(c: String, _source: Node3D, engine: Node, owner_id: int) -> int:
	if not ("for each " in c) or not engine: return 1
	var count := 0
	if "creature you control" in c or "creatures you control" in c:
		for p in engine.battlefield_non_lands:
			if is_instance_valid(p) and MagicRules.is_creature(p.card_data, 0, p) and engine.get_card_owner_id(p) == owner_id:
				count += 1
	elif "opponent" in c:
		for pid in [1, 2, 3, 4]:
			if pid != owner_id and int(engine.player_life.get(pid, 0)) > 0:
				count += 1
	elif "card in your graveyard" in c or "cards in your graveyard" in c:
		var gy: Array = engine.graveyard_stack if owner_id == engine.local_player_id else engine.player_graveyards.get(owner_id, [])
		count = gy.size()
	elif "land you control" in c or "lands you control" in c:
		for l in engine.battlefield_lands:
			if is_instance_valid(l) and engine.get_card_owner_id(l) == owner_id:
				count += 1
	return max(1, count)

static func _handle_scry_or_surveil(c: String, engine: Node, owner_id: int, is_surveil: bool) -> void:
	if not engine: return
	var kw := "surveil " if is_surveil else "scry "
	var amount := _extract_number(c, kw)
	var lib: Array = engine.library_stack if owner_id == engine.local_player_id else engine.player_libraries.get(owner_id, [])
	if lib.is_empty() or amount <= 0: return
	var count: int = mini(amount, lib.size())
	var top_cards: Array = []
	for i in range(count):
		var idx: int = lib.size() - 1 - i
		var card_n: Node3D = lib[idx]
		if is_instance_valid(card_n):
			top_cards.append(card_n)

	if owner_id != engine.local_player_id:
		var my_lands := 0
		for l in engine.battlefield_lands:
			if is_instance_valid(l) and engine.get_card_owner_id(l) == owner_id: my_lands += 1
		for card_n in top_cards:
			var is_l := MagicRules.is_land(card_n.card_data)
			var cmc := int(card_n.card_data.get("cmc", 0))
			var ol := str(MagicRules.get_card_attribute(card_n.card_data, "oracle_text", "")).to_lower()
			var has_gy_play := "flashback" in ol or "escape" in ol or "unearth" in ol
			var send_away := (my_lands >= 4 and is_l) or (my_lands <= 2 and not is_l and cmc >= 5) or (is_surveil and has_gy_play)
			if send_away:
				lib.erase(card_n)
				if is_surveil:
					if card_n.has_method("make_active"): card_n.make_active(card_n.card_data)
					engine._on_card_to_graveyard(card_n)
				else:
					lib.push_front(card_n)
		engine.zone_manager.update_zone_counters()
		return

	for card_n in top_cards:
		if card_n.has_method("make_active"): card_n.make_active(card_n.card_data)
	engine.hud_manager.open_scry_surveil_popup(is_surveil, top_cards)

static func _handle_temp_keywords(c: String, source: Node3D, target: Variant, engine: Node, owner_id: int) -> void:
	var granted: Array[String] = []
	for kw in ContinuousEffectsEngine.GRANTABLE_KEYWORDS:
		if kw in c:
			granted.append(kw)
	if granted.is_empty(): return
	for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
		var existing: Array = n.get_meta("temp_granted_keywords") if n.has_meta("temp_granted_keywords") else []
		for kw in granted:
			if not (kw in existing): existing.append(kw)
		n.set_meta("temp_granted_keywords", existing)
	if engine and engine.has_method("run_state_based_actions"):
		engine.run_state_based_actions()

static func _handle_temp_keywords_async(c: String, source: Node3D, target: Variant, engine: Node, owner_id: int, on_done: Callable) -> void:
	var choice_seg := c.substr(c.find("your choice of ") + 15)
	var choices: Array[String] = []
	for kw in ContinuousEffectsEngine.GRANTABLE_KEYWORDS:
		if kw in choice_seg:
			choices.append(kw)
	var affected := _resolve_affected_permanents(c, source, target, engine, owner_id)
	if choices.size() <= 1 or affected.is_empty():
		_handle_temp_keywords(c, source, target, engine, owner_id)
		if on_done.is_valid(): on_done.call(true)
		return
	if engine and owner_id == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
		var opts: Array[String] = []
		for kw in choices:
			opts.append(kw.capitalize())
		engine.hud_manager.open_choice_popup("CHOOSE ABILITY TO GRANT", opts, func(idx: int):
			var picked := choices[idx] if (idx >= 0 and idx < choices.size()) else choices[0]
			for n in affected:
				if is_instance_valid(n):
					var existing: Array = n.get_meta("temp_granted_keywords") if n.has_meta("temp_granted_keywords") else []
					if not (picked in existing): existing.append(picked)
					n.set_meta("temp_granted_keywords", existing)
			if engine.has_method("run_state_based_actions"):
				engine.run_state_based_actions()
			if on_done.is_valid(): on_done.call(true)
		)
		return
	# AI picks highest-value keyword
	var best_kw := choices[0]
	for pref in ["indestructible", "hexproof", "lifelink", "flying", "deathtouch", "first strike", "double strike", "vigilance", "trample", "menace", "haste"]:
		if pref in choices:
			best_kw = pref
			break
	for n in affected:
		if is_instance_valid(n):
			var existing: Array = n.get_meta("temp_granted_keywords") if n.has_meta("temp_granted_keywords") else []
			if not (best_kw in existing): existing.append(best_kw)
			n.set_meta("temp_granted_keywords", existing)
	if engine and engine.has_method("run_state_based_actions"):
		engine.run_state_based_actions()
	if on_done.is_valid(): on_done.call(true)

static func _handle_return_to_hand(c: String, source: Node3D, target: Variant, engine: Node, owner_id: int, on_done: Callable) -> void:
	if not engine:
		if on_done.is_valid(): on_done.call(false)
		return
	var is_optional := "you may " in c
	var want_land := "land" in c and not ("nonland" in c)
	var want_creat := "creature" in c and not ("noncreature" in c)
	var want_art := "artifact" in c
	var want_ench := "enchantment" in c
	var exclude_self := ("another" in c or "other " in c)
	var cands: Array[Node3D] = []
	var pool: Array = engine.battlefield_lands if want_land else (engine.battlefield_non_lands + engine.battlefield_lands)
	for n in pool:
		if not is_instance_valid(n) or not n.is_on_battlefield: continue
		if engine.get_card_controller_id(n) != owner_id: continue
		if exclude_self and n == source: continue
		var fi: int = int(n.get("active_face_index")) if "active_face_index" in n else 0
		if want_land and not MagicRules.is_land(n.card_data, fi): continue
		if want_creat and not MagicRules.is_creature(n.card_data, fi, n): continue
		var tl_r := MagicRules.get_effective_type_line(n.card_data, fi, n).to_lower()
		if want_art and not ("artifact" in tl_r): continue
		if want_ench and not ("enchantment" in tl_r): continue
		if "nonland" in c and MagicRules.is_land(n.card_data, fi): continue
		cands.append(n)
	if cands.is_empty():
		if on_done.is_valid(): on_done.call(true)
		return
	if owner_id == engine.local_player_id and (cands.size() > 1 or is_optional) and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
		var opts: Array[String] = []
		for cand in cands:
			var lbl := str(cand.card_data.get("name", "Permanent"))
			if cand.is_tapped: lbl += " (Tapped)"
			opts.append(lbl)
		if is_optional:
			opts.append("Decline (Keep on Battlefield)")
		var title := "CHOOSE A LAND TO RETURN TO HAND" if want_land else "CHOOSE A PERMANENT TO RETURN TO HAND"
		engine.hud_manager.open_choice_popup(title, opts, func(idx: int):
			if idx >= 0 and idx < cands.size() and is_instance_valid(cands[idx]):
				engine._on_card_returned_to_hand(cands[idx])
			if on_done.is_valid(): on_done.call(true)
		)
		return
	# Single candidate or AI: avoid bouncing the newly played bounce land; prefer a tapped other land, else tap an untapped other land for mana first
	var chosen: Node3D = null
	for cand in cands:
		if cand != source and cand.is_tapped:
			chosen = cand
			break
	if chosen == null:
		for cand in cands:
			if cand != source and not cand.is_tapped:
				chosen = cand
				if want_land and "parsed_abilities" in cand:
					var m_abs: Array = cand.parsed_abilities.get("mana_abilities", [])
					if not m_abs.is_empty() and engine.mana_system and owner_id == engine.local_player_id:
						engine.mana_system.add_mana_from_ability(cand, m_abs[0])
					else:
						cand.toggle_tap()
				else:
					cand.toggle_tap()
				break
	if chosen == null:
		chosen = cands[0]
	engine._on_card_returned_to_hand(chosen)
	if on_done.is_valid(): on_done.call(true)

static func _handle_set_base_pt(c: String, source: Node3D, target: Variant, engine: Node, owner_id: int) -> void:
	ContinuousEffectsEngine._ensure_regex()
	var m := ContinuousEffectsEngine._BASE_PT_REGEX.search(c)
	if not m: return
	var bp := m.get_string(1).to_int()
	var bt := m.get_string(2).to_int()
	for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
		n.set_meta("base_pt_override", Vector2i(bp, bt))

static func _handle_fight(source: Node3D, target: Variant, engine: Node) -> void:
	var fighter_a: Node3D = source
	var fighter_b: Node3D = null
	if target is Array and (target as Array).size() >= 2:
		if (target as Array)[0] is Node3D and is_instance_valid((target as Array)[0]):
			fighter_a = (target as Array)[0] as Node3D
		if (target as Array)[1] is Node3D and is_instance_valid((target as Array)[1]):
			fighter_b = (target as Array)[1] as Node3D
	elif target is Node3D and is_instance_valid(target):
		fighter_b = target as Node3D
	if not fighter_a or not is_instance_valid(fighter_a) or not fighter_b or not is_instance_valid(fighter_b): return
	source = fighter_a
	var tgt := fighter_b
	var src_pow: int = int(source.get("dynamic_power")) if source.get("dynamic_power") != null else 0
	var tgt_pow: int = int(tgt.get("dynamic_power")) if tgt.get("dynamic_power") != null else 0
	if src_pow > 0 and not MagicRules.has_protection_from(tgt, source):
		var eff_s_dmg := RulesReplacementAndStatic.apply_damage_replacements(source, tgt, src_pow, false, engine)
		if eff_s_dmg > 0:
			var src_wither: bool = source.has_method("has_keyword") and (bool(source.has_keyword("infect")) or bool(source.has_keyword("wither")))
			if src_wither and tgt.has_method("modify_counters"):
				tgt.modify_counters(-eff_s_dmg)
			elif "marked_damage" in tgt:
				tgt.marked_damage += eff_s_dmg
				if source.has_method("has_keyword") and bool(source.has_keyword("deathtouch")):
					tgt.has_deathtouch_damage = true
			if source.has_method("has_keyword") and bool(source.has_keyword("lifelink")):
				engine.modify_life(engine.get_card_owner_id(source), eff_s_dmg)
			tgt.refresh_visual_status()
			_emit_damage(engine, source, tgt, eff_s_dmg)
	if tgt_pow > 0 and not MagicRules.has_protection_from(source, tgt):
		var eff_t_dmg := RulesReplacementAndStatic.apply_damage_replacements(tgt, source, tgt_pow, false, engine)
		if eff_t_dmg > 0:
			var tgt_wither: bool = tgt.has_method("has_keyword") and (bool(tgt.has_keyword("infect")) or bool(tgt.has_keyword("wither")))
			if tgt_wither and source.has_method("modify_counters"):
				source.modify_counters(-eff_t_dmg)
			elif "marked_damage" in source:
				source.marked_damage += eff_t_dmg
				if tgt.has_method("has_keyword") and bool(tgt.has_keyword("deathtouch")):
					source.has_deathtouch_damage = true
			if tgt.has_method("has_keyword") and bool(tgt.has_keyword("lifelink")):
				engine.modify_life(engine.get_card_owner_id(tgt), eff_t_dmg)
			source.refresh_visual_status()
			_emit_damage(engine, tgt, source, eff_t_dmg)

static func _matches_sacrifice_filter(c: String, n: Node3D, source: Node3D) -> bool:
	if c == "sacrifice it" or c == "sacrifice it." or "sacrifice this " in c or "sacrifice ~" in c:
		return n == source
	if "another" in c and n == source: return false
	var tl := MagicRules.get_card_type_line(n.card_data).to_lower()
	if "nonland" in c and MagicRules.is_land(n.card_data): return false
	if "creature" in c and not ("noncreature" in c): return MagicRules.is_creature(n.card_data, 0, n)
	if "artifact" in c: return "artifact" in tl
	if "enchantment" in c: return "enchantment" in tl
	if "planeswalker" in c: return "planeswalker" in tl
	if "land" in c and not ("nonland" in c): return MagicRules.is_land(n.card_data)
	if "permanent" in c: return true
	return false

static func _handle_sacrifice(c: String, source: Node3D, target: Variant, engine: Node, owner_id: int, on_done: Callable = Callable()) -> void:
	if not engine:
		if on_done.is_valid(): on_done.call(false)
		return
	var is_optional := "you may " in c
	var pids: Array[int] = _resolve_affected_players(c, engine, owner_id, target)
	var all_perms: Array = engine.battlefield_non_lands + engine.battlefield_lands
	var any_sac := [false]
	var run_sac_idx := [Callable()]
	run_sac_idx[0] = func(p_i: int):
		if p_i >= pids.size():
			if on_done.is_valid(): on_done.call(any_sac[0])
			return
		var pid: int = pids[p_i]
		var cands: Array[Node3D] = []
		for n in all_perms:
			if is_instance_valid(n) and n.is_on_battlefield and engine.get_card_controller_id(n) == pid:
				if _matches_sacrifice_filter(c, n, source):
					cands.append(n)
		if cands.is_empty():
			run_sac_idx[0].call(p_i + 1)
			return
		if pid == engine.local_player_id and (cands.size() > 1 or is_optional) and DisplayServer.get_name() != "headless" and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
			var opts: Array[String] = []
			for cand in cands:
				var lbl := str(cand.card_data.get("name", "Permanent"))
				if MagicRules.is_creature(cand.card_data, 0, cand):
					lbl += " (%d/%d)" % [int(cand.dynamic_power), int(cand.dynamic_toughness)]
				opts.append(lbl)
			if is_optional:
				opts.append("Decline (Don't Sacrifice)")
			engine.hud_manager.open_choice_popup("CHOOSE A PERMANENT TO SACRIFICE", opts, func(idx: int):
				if idx >= 0 and idx < cands.size() and is_instance_valid(cands[idx]):
					engine._on_card_to_graveyard(cands[idx])
					any_sac[0] = true
				run_sac_idx[0].call(p_i + 1)
			)
			return
		elif pid == engine.local_player_id:
			engine._on_card_to_graveyard(cands[0])
			any_sac[0] = true
		else:
			cands.sort_custom(func(a: Node3D, b: Node3D):
				var sa: float = float(a.card_data.get("cmc", 0.0)) + (100.0 if (a.has_meta("is_commander") and bool(a.get_meta("is_commander"))) else 0.0)
				var sb: float = float(b.card_data.get("cmc", 0.0)) + (100.0 if (b.has_meta("is_commander") and bool(b.get_meta("is_commander"))) else 0.0)
				return sa < sb
			)
			engine._on_card_to_graveyard(cands[0])
			any_sac[0] = true
		run_sac_idx[0].call(p_i + 1)
	run_sac_idx[0].call(0)

static func _handle_redirect_target(target: Variant, engine: Node, owner_id: int) -> void:
	if not engine or target == null: return
	var req := ""
	if target is Node3D and is_instance_valid(target):
		req = str(target.get_meta("target_requirement")) if target.has_meta("target_requirement") else ""
		if not req.is_empty():
			for p in engine.battlefield_non_lands + engine.battlefield_lands:
				if is_instance_valid(p) and p != (target.get_meta("chosen_target") if target.has_meta("chosen_target") else null) and MagicRules.is_legal_target(p, req, owner_id, target as Node3D):
					target.set_meta("chosen_target", p)
					return
	elif target is Object and "target_requirement" in target:
		req = str(target.target_requirement)
		if not req.is_empty():
			for p in engine.battlefield_non_lands + engine.battlefield_lands:
				if is_instance_valid(p) and p != target.target_ref and MagicRules.is_legal_target(p, req, owner_id, target.source_card):
					target.target_ref = p
					return

static func _handle_counter_spell(target: Variant, engine: Node, clause: String = "") -> void:
	if not engine or target == null: return
	if "unless " in clause and "pays " in clause:
		var p_rx := MagicRules.rx("pays?\\s+(\\{[^\\}]+\\}(?:\\{[^\\}]+\\})*)")
		var pm := p_rx.search(clause)
		if pm:
			var pay_cost := pm.get_string(1).to_upper()
			var t_ctrl: int = engine.get_card_owner_id(target) if target is Node3D else (int(target.controller_id) if (target is Object and "controller_id" in target) else 1)
			if engine.can_pay_and_drain_cost(pay_cost, t_ctrl, {}):
				return
	if not engine or target == null: return
	if target is Node3D and MagicRules.is_spell_uncounterable(target as Node3D, engine):
		return
	if target in engine.active_stack:
		engine.active_stack.erase(target)
		_play_sfx(engine, "fizzle")
		_notify_stack(engine, engine.active_stack.size())
		if target is Node3D and is_instance_valid(target):
			var t_node := target as Node3D
			if t_node.has_method("set_highlight"): t_node.set_highlight(false)
			if t_node.has_meta("cast_via_flashback") and bool(t_node.get_meta("cast_via_flashback")):
				t_node.remove_meta("cast_via_flashback")
				engine.zone_manager.move_to_exile(t_node)
			else:
				engine.zone_manager.move_to_graveyard(t_node)
			engine.event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": str(t_node.card_data.get("name", "Spell")) + " (Countered)"})
		else:
			engine.event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": str(target.name) + " (Countered)"})

static func _matches_library_filter(card_data: Dictionary, clause: String) -> bool:
	var tl := MagicRules.get_card_type_line(card_data).to_lower()
	var cl := clause.to_lower()
	if "basic " in cl and not ("basic" in tl):
		return false
	if "nonland" in cl and "land" in tl:
		return false
	if "noncreature" in cl and "creature" in tl:
		return false

	var land_subtypes := ["plains", "island", "swamp", "mountain", "forest"]
	var mentioned_subtypes: Array[String] = []
	for st in land_subtypes:
		if st in cl:
			mentioned_subtypes.append(st)

	if not mentioned_subtypes.is_empty():
		var sub_ok := false
		for st in mentioned_subtypes:
			if st in tl:
				sub_ok = true; break
		if not sub_ok: return false
	else:
		var want_types: Array[String] = []
		for t_kw in ["land", "creature", "artifact", "enchantment", "planeswalker", "instant", "sorcery", "battle"]:
			if t_kw in cl and not (("non" + t_kw) in cl):
				want_types.append(t_kw)
		if not want_types.is_empty():
			var type_ok := false
			for wt in want_types:
				if wt in tl:
					type_ok = true; break
			if not type_ok: return false

	# Mana value / CMC restrictions (e.g. Trinket Mage: "mana value 1 or less", Tribute Mage: "mana value 2")
	var cmc_val: int = int(card_data.get("cmc", 0))
	var mv_cmp_rx := MagicRules.rx("mana value (\\d+) or (less|greater|more)")
	var mv_cm := mv_cmp_rx.search(cl)
	if mv_cm:
		var n_mv := mv_cm.get_string(1).to_int()
		var dir_mv := mv_cm.get_string(2)
		if dir_mv == "less" and cmc_val > n_mv: return false
		if (dir_mv == "greater" or dir_mv == "more") and cmc_val < n_mv: return false
	else:
		var mv_eq_rx := MagicRules.rx("mana value (\\d+)(?:\\s|$|,|\\.)")
		var mv_em := mv_eq_rx.search(cl)
		if mv_em and cmc_val != mv_em.get_string(1).to_int():
			return false

	# Power / Toughness restrictions (e.g. Imperial Recruiter: "power 2 or less")
	var p_cmp_rx := MagicRules.rx("power (\\d+) or (less|greater|more)")
	var p_cm := p_cmp_rx.search(cl)
	if p_cm:
		var n_p := p_cm.get_string(1).to_int()
		var p_val := MagicRules.get_base_power(card_data)
		if p_cm.get_string(2) == "less" and p_val > n_p: return false
		if p_cm.get_string(2) != "less" and p_val < n_p: return false
	var t_cmp_rx := MagicRules.rx("toughness (\\d+) or (less|greater|more)")
	var t_cm := t_cmp_rx.search(cl)
	if t_cm:
		var n_t := t_cm.get_string(1).to_int()
		var t_val := MagicRules.get_base_toughness(card_data)
		if t_cm.get_string(2) == "less" and t_val > n_t: return false
		if t_cm.get_string(2) != "less" and t_val < n_t: return false

	return true

static func _handle_library_search(c: String, engine: Node, owner_id: int, target: Variant = null) -> void:
	if not engine: return
	var search_pids: Array[int] = []
	if "exiled this way" in c and engine.has_meta("exiled_controllers_this_spell"):
		for ep in (engine.get_meta("exiled_controllers_this_spell") as Array):
			search_pids.append(int(ep))
	elif "its controller" in c or "that creature's controller" in c or "that permanent's controller" in c or "searches their library" in c or "search their library" in c:
		var t_pid: int = int(engine.get_meta("last_target_controller_id")) if engine.has_meta("last_target_controller_id") else -1
		if t_pid <= 0 and target is Node3D and is_instance_valid(target):
			t_pid = engine.get_card_controller_id(target)
		elif t_pid <= 0 and target is int and int(target) > 0:
			t_pid = int(target)
		if t_pid > 0:
			search_pids.append(t_pid)
	elif "each opponent" in c or "each player" in c:
		var apnap_s: Array[int] = engine.get_apnap_player_order(true) if engine.has_method("get_apnap_player_order") else [1, 2, 3, 4]
		for p in apnap_s:
			if int(engine.player_life.get(p, 0)) > 0 and ("each player" in c or p != owner_id):
				search_pids.append(p)
	if search_pids.is_empty():
		search_pids.append(owner_id)

	var to_battlefield := "onto the battlefield" in c
	var to_top := (not to_battlefield) and ("on top of" in c or "put that card on top" in c or "put it on top" in c or "then shuffle and put that card on top" in c)
	var to_graveyard := (not to_battlefield) and (not to_top) and ("into your graveyard" in c or "into a graveyard" in c)
	var to_exile := (not to_battlefield) and (not to_top) and (not to_graveyard) and ("into exile" in c or "exile that card" in c or "exile it" in c)
	var enter_tapped := "tapped" in c

	for spid in search_pids:
		var search_blocked := false
		var top_4_only := false
		for p_sr in engine.battlefield_non_lands + engine.battlefield_lands:
			if not is_instance_valid(p_sr) or not p_sr.is_on_battlefield: continue
			if "abilities_removed" in p_sr and bool(p_sr.abilities_removed): continue
			var sr_ctrl: int = engine.get_card_controller_id(p_sr)
			var sr_ol := OracleParser.get_active_oracle_text_for_permanent(p_sr).to_lower()
			if "players can't search libraries" in sr_ol or ("opponents can't search libraries" in sr_ol and sr_ctrl != spid):
				search_blocked = true; break
			if "searches the top four cards of that library instead" in sr_ol and sr_ctrl != spid:
				top_4_only = true
		if search_blocked:
			if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
				engine.hud_manager.show_toast("Library search prevented!", Color(1.0, 0.55, 0.30, 1.0))
			continue
		var lib: Array = engine.library_stack if spid == engine.local_player_id else engine.player_libraries.get(spid, [])
		var search_pool: Array = lib.slice(maxi(0, lib.size() - 4), lib.size()) if top_4_only else lib
		var matches: Array = []
		for card in search_pool:
			if is_instance_valid(card) and _matches_library_filter(card.card_data, c):
				matches.append(card)

		if matches.is_empty():
			if spid == engine.local_player_id:
				engine.zone_manager.shuffle_library()
			else:
				lib.shuffle()
				_play_sfx(engine, "shuffle")
			continue

		var is_dual_cultivate := ("up to two" in c and "onto the battlefield" in c and "into your hand" in c)
		if is_dual_cultivate and matches.size() >= 1:
			var first_c: Node3D = matches[0]
			engine.put_library_card_onto_battlefield(first_c, spid, enter_tapped)
			if matches.size() >= 2:
				var second_c: Node3D = matches[1]
				if spid == engine.local_player_id:
					engine._on_tutor_card_selected(second_c)
				else:
					lib.erase(second_c)
					lib.shuffle()
					if second_c.has_method("make_active"): second_c.make_active(second_c.card_data)
					engine.zone_manager.move_to_hand(second_c)
			continue
		var search_count := 1
		var word_counts := {"two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7}
		for wk in word_counts.keys():
			if (" " + wk + " ") in c or ("up to " + wk) in c:
				search_count = maxi(search_count, int(word_counts[wk]))
		var num_m := MagicRules.rx("(?:for|up to)\\s+(\\d+)\\s+").search(c)
		if num_m:
			search_count = maxi(search_count, num_m.get_string(1).to_int())
		var max_picks: int = mini(search_count, matches.size())

		if spid != engine.local_player_id:
			var rem_matches := matches.duplicate()
			for _pi in range(max_picks):
				if rem_matches.is_empty(): break
				var chosen: Node3D = engine.ai_controller.pick_ai_library_card(spid, rem_matches, c) if (engine.get("ai_controller") != null and engine.ai_controller.has_method("pick_ai_library_card")) else rem_matches[0]
				rem_matches.erase(chosen)
				if to_battlefield:
					engine.put_library_card_onto_battlefield(chosen, spid, enter_tapped)
				elif to_top:
					lib.erase(chosen)
					engine.zone_manager.move_to_top_library(chosen)
				elif to_graveyard:
					lib.erase(chosen)
					engine.zone_manager.move_to_graveyard(chosen)
				elif to_exile:
					lib.erase(chosen)
					engine.zone_manager.move_to_exile(chosen)
				else:
					lib.erase(chosen)
					var opp_hc: Node3D = engine.player_hand_containers.get(spid, null)
					if opp_hc != null and is_instance_valid(opp_hc):
						var gt_o: Transform3D = chosen.global_transform
						chosen.reparent(opp_hc, true)
						chosen.global_transform = gt_o
					if chosen.has_method("make_active"): chosen.make_active(chosen.card_data)
					engine.player_hands.get(spid, []).append(chosen)
					engine.zone_manager.update_opponent_hand_positions(spid, true)
			lib.shuffle()
			_play_sfx(engine, "shuffle")
			continue

		var label_dest := "Battlefield" if to_battlefield else ("Top of Library" if to_top else ("Graveyard" if to_graveyard else ("Exile" if to_exile else "Hand")))
		var cap_spid := spid
		var rem_human := matches.duplicate()
		var picked_so_far := [0]
		var _prompt_next_pick := [Callable()]
		_prompt_next_pick[0] = func():
			if picked_so_far[0] >= max_picks or rem_human.is_empty():
				engine.zone_manager.shuffle_library()
				return
			var step_hdr := (" (%d/%d)" % [picked_so_far[0] + 1, max_picks]) if max_picks > 1 else ""
			var title := "SEARCH LIBRARY -> %s%s (%d matching)" % [label_dest.to_upper(), step_hdr, rem_human.size()]
			engine.hud_manager.open_zone_viewer(title, rem_human, cap_spid, func(chosen_card: Node3D):
				rem_human.erase(chosen_card)
				picked_so_far[0] += 1
				if to_battlefield:
					engine.put_library_card_onto_battlefield(chosen_card, cap_spid, enter_tapped)
				elif to_top:
					engine.library_stack.erase(chosen_card)
					engine.zone_manager.move_to_top_library(chosen_card)
				elif to_graveyard:
					engine.library_stack.erase(chosen_card)
					engine.zone_manager.move_to_graveyard(chosen_card)
				elif to_exile:
					engine.library_stack.erase(chosen_card)
					engine.zone_manager.move_to_exile(chosen_card)
				else:
					engine.library_stack.erase(chosen_card)
					if engine.hand_container != null and is_instance_valid(engine.hand_container):
						var gt_h: Transform3D = chosen_card.global_transform
						chosen_card.reparent(engine.hand_container, true)
						chosen_card.global_transform = gt_h
					if chosen_card.has_method("make_active"): chosen_card.make_active(chosen_card.card_data)
					engine.connect_card_signals(chosen_card)
					engine.hand_cards.append(chosen_card)
					engine.zone_manager.update_hand_positions(true)
				_prompt_next_pick[0].call()
			)
		_prompt_next_pick[0].call()


static func _handle_copy_spell(target: Variant, engine: Node, owner_id: int) -> void:
	if not engine or target == null: return
	if target is Object and not (target is Node3D) and "effect_text" in target:
		var req_a: String = str(target.target_requirement) if "target_requirement" in target else ""
		var cp_obj := {"effect_raw": str(target.effect_text), "target_requirement": req_a}
		var old_tgt_a: Variant = target.target_ref
		if owner_id == engine.local_player_id and old_tgt_a != null and not req_a.is_empty() and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
			engine.hud_manager.open_choice_popup("COPY TARGET — %s" % str(target.name).to_upper(), ["Keep Existing Target", "Choose New Target"], func(ci: int):
				if ci == 1:
					engine.hud_manager.start_generic_targeting("NEW TARGET (%s)" % req_a.to_upper(), func(nt):
						engine._finalize_push_ability_to_stack(target.source_card, cp_obj, "Ability Copy", nt)
					, req_a, target.source_card, str(target.effect_text))
				else:
					engine._finalize_push_ability_to_stack(target.source_card, cp_obj, "Ability Copy", old_tgt_a)
			)
			return
		if engine.has_method("_finalize_push_ability_to_stack"):
			engine._finalize_push_ability_to_stack(target.source_card, cp_obj, "Ability Copy", old_tgt_a)
		return
	if target is Node3D and is_instance_valid(target):
		var t_node := target as Node3D
		var face_idx: int = int(t_node.get("active_face_index")) if "active_face_index" in t_node else 0
		var tl_cp := MagicRules.get_card_type_line(t_node.card_data, face_idx).to_lower()
		if not ("instant" in tl_cp or "sorcery" in tl_cp) and engine.has_method("spawn_token_copy"):
			engine.spawn_token_copy(t_node)
			return
		var eff := str(MagicRules.get_card_attribute(t_node.card_data, "oracle_text", "", face_idx))
		var req_s: String = str(t_node.get_meta("target_requirement")) if t_node.has_meta("target_requirement") else OracleParser.extract_target_requirement(eff)
		var copy_obj := {
			"effect_raw": eff,
			"target_requirement": req_s
		}
		var tgt_ref: Variant = t_node.get_meta("chosen_target") if t_node.has_meta("chosen_target") else null
		if owner_id == engine.local_player_id and tgt_ref != null and not req_s.is_empty() and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
			engine.hud_manager.open_choice_popup("COPY SPELL TARGET — %s" % str(t_node.card_data.get("name", "Spell")).to_upper(), ["Keep Existing Target", "Choose New Target"], func(ci: int):
				if ci == 1:
					engine.hud_manager.start_generic_targeting("NEW TARGET (%s)" % req_s.to_upper(), func(nt):
						engine._finalize_push_ability_to_stack(t_node, copy_obj, "Spell Copy", nt)
					, req_s, t_node, eff)
				else:
					engine._finalize_push_ability_to_stack(t_node, copy_obj, "Spell Copy", tgt_ref)
			)
			return
		if engine.has_method("_finalize_push_ability_to_stack"):
			engine._finalize_push_ability_to_stack(t_node, copy_obj, "Spell Copy", tgt_ref)

static func _handle_put_linked_exile_to_gy(source: Node3D, engine: Node, owner_id: int = 1, on_done: Callable = Callable()) -> void:
	if not engine:
		if on_done.is_valid(): on_done.call(false)
		return
	engine.set_meta("last_linked_exile_card", {})
	if not source or not is_instance_valid(source) or not source.has_meta("linked_exiled_cards"):
		if on_done.is_valid(): on_done.call(false)
		return
	var linked: Array = source.get_meta("linked_exiled_cards")
	var valid_nodes: Array = []
	for item in linked:
		if item is Node3D and is_instance_valid(item):
			valid_nodes.append(item)
	if valid_nodes.is_empty():
		if not linked.is_empty():
			var d_entry: Variant = linked.pop_front()
			source.set_meta("linked_exiled_cards", linked)
			if d_entry is Dictionary:
				engine.set_meta("last_linked_exile_card", d_entry.duplicate())
				if on_done.is_valid(): on_done.call(true)
				return
		if on_done.is_valid(): on_done.call(false)
		return

	var finish_pick := func(chosen_n: Node3D):
		var cur_lk: Array = source.get_meta("linked_exiled_cards") if is_instance_valid(source) and source.has_meta("linked_exiled_cards") else []
		cur_lk.erase(chosen_n)
		if is_instance_valid(source):
			source.set_meta("linked_exiled_cards", cur_lk)
			if engine.zone_manager and engine.zone_manager.has_method("_update_linked_exile_for_host"):
				engine.zone_manager._update_linked_exile_for_host(source)
		if is_instance_valid(chosen_n):
			engine.set_meta("last_linked_exile_card", chosen_n.card_data.duplicate() if "card_data" in chosen_n else {})
			if chosen_n.has_meta("exiled_under_card"): chosen_n.remove_meta("exiled_under_card")
			if chosen_n.has_method("set_exiled_under_tint"): chosen_n.set_exiled_under_tint(false)
			if engine.zone_manager and engine.zone_manager.has_method("move_to_graveyard"):
				engine.zone_manager.move_to_graveyard(chosen_n)
		if on_done.is_valid(): on_done.call(true)

	if owner_id == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_zone_viewer"):
		var src_name := str(source.card_data.get("name", "Card")) if source else "Card"
		engine.hud_manager.open_zone_viewer("CHOOSE EXILED CARD — %s" % src_name.to_upper(), valid_nodes, owner_id, finish_pick)
	else:
		finish_pick.call(valid_nodes[0] as Node3D)

static func _handle_put_on_library(c: String, source: Node3D, target: Variant, engine: Node, owner_id: int = 1) -> void:
	if not engine or not engine.zone_manager: return
	if "from your hand" in c or "from their hand" in c:
		var put_cnt := maxi(1, _extract_number(c, "put "))
		var to_bottom := ("bottom" in c)
		if owner_id == engine.local_player_id:
			if engine.hud_manager and engine.hud_manager.has_method("open_put_from_hand_on_library"):
				engine.hud_manager.open_put_from_hand_on_library(put_cnt, to_bottom)
		else:
			var h_arr: Array = engine.player_hands.get(owner_id, [])
			for _i in range(mini(put_cnt, h_arr.size())):
				if h_arr.is_empty(): break
				var hc: Node3D = h_arr.back()
				if is_instance_valid(hc):
					if to_bottom: engine.zone_manager.move_to_bottom_library(hc)
					else: engine.zone_manager.move_to_top_library(hc)
		return
	var card_to_move: Node3D = null
	if "target" in c and target is Node3D and is_instance_valid(target):
		card_to_move = target as Node3D
	elif source != null and is_instance_valid(source):
		card_to_move = source
	if card_to_move == null: return
	if "bottom" in c:
		engine.zone_manager.move_to_bottom_library(card_to_move)
	else:
		engine.zone_manager.move_to_top_library(card_to_move)

static func _handle_look_top_cards(c: String, engine: Node, owner_id: int) -> void:
	if not engine: return
	var amount := maxi(1, _extract_number(c, "top "))
	var pick_count := 1
	if "put " in c:
		pick_count = maxi(1, _extract_number(c, "put "))
	var inst_idx := c.find("instead if ")
	if inst_idx != -1:
		var cond_part := c.substr(inst_idx + 11).strip_edges().trim_suffix(".")
		if evaluate_condition(cond_part, null, engine, owner_id):
			var before_inst := c.substr(0, inst_idx)
			var last_dot := before_inst.rfind(".")
			var alt_clause := before_inst.substr(last_dot + 1).strip_edges() if last_dot != -1 else before_inst.strip_edges()
			if "each of those" in alt_clause or "all of them" in alt_clause or "all of those" in alt_clause:
				pick_count = amount
			elif "put " in alt_clause:
				pick_count = maxi(1, _extract_number(alt_clause, "put "))
	if "power 4 or greater" in c and "instead" in c:
		if evaluate_condition("you control a creature with power 4 or greater", null, engine, owner_id):
			pick_count = maxi(pick_count, 2)
	var dest_zone := "battlefield" if ("onto the battlefield" in c or "to the battlefield" in c) else "hand"
	var rest_zone := "graveyard" if ("rest into your graveyard" in c or "rest into a graveyard" in c) else "bottom"
	var is_reveal := "reveal " in c
	var is_optional := "you may put" in c
	var filter_type := ""
	if "dragon" in c: filter_type = "dragon"
	elif "creature card" in c: filter_type = "creature"
	elif "land card" in c: filter_type = "land"
	elif "artifact card" in c: filter_type = "artifact"
	elif "enchantment card" in c: filter_type = "enchantment"
	elif "permanent card" in c: filter_type = "permanent"

	if owner_id == engine.local_player_id:
		var top_cards: Array = []
		for i in range(amount):
			if engine.library_stack.is_empty(): break
			var card_n: Node3D = engine.library_stack.pop_back()
			if card_n.has_method("make_active"): card_n.make_active(card_n.card_data)
			engine.connect_card_signals(card_n)
			top_cards.append(card_n)
		if top_cards.is_empty(): return
		if is_reveal and engine.event_ledger:
			var rev_names: Array[String] = []
			for rc in top_cards:
				if is_instance_valid(rc): rev_names.append(str(rc.card_data.get("name", "Card")))
			engine.event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": "P%d revealed %d cards: %s" % [owner_id, rev_names.size(), ", ".join(rev_names)]})
		if pick_count >= top_cards.size() and filter_type.is_empty() and dest_zone == "hand":
			for c_node in top_cards:
				if not is_instance_valid(c_node): continue
				var gt: Transform3D = c_node.global_transform
				c_node.reparent(engine.hand_container, true)
				c_node.global_transform = gt
				engine.hand_cards.append(c_node)
			if is_reveal and engine.hud_manager and engine.hud_manager.has_method("show_revealed_cards_banner"):
				engine.hud_manager.show_revealed_cards_banner(owner_id, top_cards, "Revealed from Library")
			if engine.zone_manager:
				engine.zone_manager.update_hand_positions(true)
				engine.zone_manager.update_zone_counters()
			engine.refresh_playable_card_glows()
		elif engine.hud_manager and engine.hud_manager.has_method("open_look_and_pick_popup"):
			engine.hud_manager.open_look_and_pick_popup(top_cards, mini(pick_count, top_cards.size()), dest_zone, rest_zone, filter_type, is_optional, owner_id)
	else:
		var lib: Array = engine.player_libraries.get(owner_id, [])
		var hand: Array = engine.player_hands.get(owner_id, [])
		var look_pool: Array = []
		for i in range(amount):
			if lib.is_empty(): break
			look_pool.append(lib.pop_back())
		if is_reveal and not look_pool.is_empty():
			var rev_names_ai: Array[String] = []
			for rc in look_pool:
				if is_instance_valid(rc):
					if rc.has_method("make_active"): rc.make_active(rc.card_data)
					rev_names_ai.append(str(rc.card_data.get("name", "Card")))
			if engine.event_ledger:
				engine.event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": "P%d revealed %d cards: %s" % [owner_id, rev_names_ai.size(), ", ".join(rev_names_ai)]})
			if engine.hud_manager and engine.hud_manager.has_method("show_revealed_cards_banner"):
				engine.hud_manager.show_revealed_cards_banner(owner_id, look_pool, "Revealed from Library")
		var picked := 0
		for card_n in look_pool:
			if not is_instance_valid(card_n): continue
			var can_pick := picked < pick_count
			if can_pick and not filter_type.is_empty():
				var c_tl := MagicRules.get_card_type_line(card_n.card_data).to_lower()
				if not (filter_type in c_tl): can_pick = false
			if can_pick:
				picked += 1
				if dest_zone == "battlefield":
					engine.put_library_card_onto_battlefield(card_n, owner_id, "tapped" in c)
				else:
					var opp_hc: Node3D = engine.player_hand_containers.get(owner_id, null)
					if opp_hc != null and is_instance_valid(opp_hc):
						var gt_o: Transform3D = (card_n as Node3D).global_transform
						card_n.reparent(opp_hc, true)
						card_n.global_transform = gt_o
					if card_n.has_method("make_active"): card_n.make_active(card_n.card_data)
					hand.append(card_n)
					if engine.zone_manager: engine.zone_manager.update_opponent_hand_positions(owner_id, true)
			else:
				if rest_zone == "graveyard" and engine.zone_manager:
					engine.zone_manager.move_to_graveyard(card_n)
				elif engine.zone_manager:
					engine.zone_manager.move_to_bottom_library(card_n)
				else:
					lib.push_front(card_n)

static func _extract_dynamic_amount(c: String, prefix: String, source: Node3D, _target: Variant, engine: Node, owner_id: int) -> int:
	if "equal to " in c or "where x is " in c or "that much" in c or "that many" in c or "for each " in c:
		var eval_v := RulesReplacementAndStatic.evaluate_expression(c, source, _target, engine, owner_id)
		if eval_v > 0:
			return eval_v
	if "that much" in c or "that many" in c:
		var tm_val: int = int(engine.get_meta("trigger_event_amount")) if (engine and engine.has_meta("trigger_event_amount")) else 1
		return maxi(1, tm_val)
	if "equal to " in c or "where x is " in c:
		if "its power" in c or "source's power" in c or "this creature's power" in c or "'s power" in c:
			if _target is Node3D and is_instance_valid(_target) and "dynamic_power" in _target:
				return maxi(0, int(_target.dynamic_power))
			if engine and engine.has_meta("last_target_power"):
				return maxi(0, int(engine.get_meta("last_target_power")))
			if source != null and is_instance_valid(source) and "dynamic_power" in source:
				return maxi(0, int(source.dynamic_power))
		if "cards in your hand" in c and engine:
			return engine.hand_cards.size() if owner_id == engine.local_player_id else (engine.player_hands.get(owner_id, []) as Array).size()
		if "the number of " in c and engine:
			var total_cnt := 0
			for sub_e in c.split(" plus "):
				var se := sub_e.strip_edges()
				var only_yours := "you control" in se or ((not "opponents control" in se) and ("you control" in c))
				for p in engine.battlefield_lands + engine.battlefield_non_lands:
					if not is_instance_valid(p) or not p.is_on_battlefield: continue
					if only_yours and engine.get_card_controller_id(p) != owner_id: continue
					var tl := MagicRules.get_card_type_line(p.card_data).to_lower()
					if "creatures" in se and MagicRules.is_creature(p.card_data, 0, p): total_cnt += 1
					elif "planeswalkers" in se and MagicRules.is_planeswalker(p.card_data): total_cnt += 1
					elif "artifacts" in se and "artifact" in tl: total_cnt += 1
					elif "enchantments" in se and "enchantment" in tl: total_cnt += 1
					elif "lands" in se and MagicRules.is_land(p.card_data): total_cnt += 1
					elif "permanents" in se: total_cnt += 1
					else:
						var sub_map := {"dragons": "dragon", "elves": "elf", "zombies": "zombie", "goblins": "goblin", "angels": "angel", "demons": "demon", "vampires": "vampire", "wizards": "wizard", "soldiers": "soldier", "warriors": "warrior", "slivers": "sliver", "spirits": "spirit", "beasts": "beast", "humans": "human", "merfolk": "merfolk", "pirates": "pirate", "knights": "knight", "clerics": "cleric", "rogues": "rogue", "shamans": "shaman", "elementals": "elemental", "constructs": "construct", "thopters": "thopter", "servos": "servo", "dinosaurs": "dinosaur", "cats": "cat", "birds": "bird", "snakes": "snake", "spiders": "spider", "wolves": "wolf", "drakes": "drake", "wurms": "wurm", "hydras": "hydra", "treasures": "treasure", "foods": "food", "clues": "clue"}
						for sub_p in sub_map:
							var sub_s: String = sub_map[sub_p]
							if sub_p in se and (sub_s in tl or (MagicRules.has_changeling(p.card_data, 0, p) and MagicRules.is_creature(p.card_data, 0, p) and not (sub_s in ["treasure", "food", "clue"]))):
								total_cnt += 1
								break
			return total_cnt
	return _extract_number(c, prefix)


static func _handle_empower_jace(c: String, engine: Node, owner_id: int) -> void:
	if not engine: return
	var n_val: int = maxi(1, _extract_number(c, "empower jace "))
	var jace_tokens: Array[Node3D] = []
	for p in engine.battlefield_non_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if engine.get_card_controller_id(p) != owner_id: continue
		if not bool(p.get("is_token")): continue
		if not MagicRules.is_planeswalker(p.card_data): continue
		var tl := MagicRules.get_card_type_line(p.card_data).to_lower()
		var nm := str(p.card_data.get("name", "")).to_lower()
		if "jace" in tl or "jace" in nm:
			jace_tokens.append(p)
	if jace_tokens.is_empty():
		if engine.has_method("_spawn_new_token"):
			var jace_data := {
				"name": "Jace",
				"type_line": "Token Planeswalker — Jace",
				"colors": ["U"],
				"loyalty": "0",
				"oracle_text": "-1: Surveil 1.\n-3: Draw a card.",
				"query": "t:token t:planeswalker t:jace",
				"starting_loyalty_counters": n_val
			}
			engine._spawn_new_token(jace_data, 1, owner_id)
		return
	if jace_tokens.size() == 1 or owner_id != engine.local_player_id:
		var target_jace: Node3D = jace_tokens[0]
		if target_jace.has_method("modify_named_counter"):
			target_jace.modify_named_counter("loyalty", n_val)
		return
	if engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
		var opts: Array[String] = []
		for jt in jace_tokens:
			var cur_l: int = jt.get_named_counter("loyalty") if jt.has_method("get_named_counter") else 0
			opts.append("%s (%d Loyalty)" % [str(jt.card_data.get("name", "Jace")), cur_l])
		engine.hud_manager.open_choice_popup("EMPOWER JACE %d — CHOOSE JACE TOKEN" % n_val, opts, func(idx: int):
			if idx >= 0 and idx < jace_tokens.size() and is_instance_valid(jace_tokens[idx]):
				jace_tokens[idx].modify_named_counter("loyalty", n_val)
		)


static func _handle_animate_permanent(c: String, source: Node3D, target: Variant, engine: Node, owner_id: int) -> void:
	var pt_rx := MagicRules.rx("(\\d+|x)\\s*/\\s*(\\d+|x)")
	var m := pt_rx.search(c)
	var bp := 0
	var bt := 0
	var has_pt: bool = false
	if m:
		has_pt = true
		var ps := m.get_string(1).to_lower()
		var ts := m.get_string(2).to_lower()
		var x_v: int = int(source.get_meta("chosen_x")) if (source != null and is_instance_valid(source) and source.has_meta("chosen_x")) else 0
		bp = x_v if ps == "x" else ps.to_int()
		bt = x_v if ts == "x" else ts.to_int()
	var is_eot := ("until end of turn" in c or "until your next turn" in c)
	var granted: Array[String] = []
	for kw in ContinuousEffectsEngine.GRANTABLE_KEYWORDS:
		if kw in c:
			granted.append(kw)
	if "can't be blocked" in c and not ("unblockable" in granted):
		granted.append("unblockable")
	for n in _resolve_affected_permanents(c, source, target, engine, owner_id):
		if "type_overrides" in n and not ("Creature" in n.type_overrides):
			n.type_overrides.append("Creature")
		if is_eot:
			n.set_meta("animated_until_eot", true)
			n.set_meta("base_pt_until_eot", true)
		else:
			n.set_meta("animated_perm", true)
			n.remove_meta("animated_until_eot")
			n.remove_meta("base_pt_until_eot")
		if has_pt:
			n.set_meta("base_pt_override", Vector2i(bp, bt))
		if not granted.is_empty():
			var meta_key := "temp_granted_keywords" if is_eot else "perm_granted_keywords"
			var existing: Array = n.get_meta(meta_key) if n.has_meta(meta_key) else []
			for kw in granted:
				if not (kw in existing): existing.append(kw)
			n.set_meta(meta_key, existing)
		if n.has_method("refresh_visual_status"):
			n.refresh_visual_status()
	if engine and engine.has_method("run_state_based_actions"):
		engine.run_state_based_actions()


static func _handle_discard_unless_sacrifice(c: String, source: Node3D, target: Variant, engine: Node, owner_id: int, on_done: Callable) -> void:
	if not engine:
		if on_done.is_valid(): on_done.call(false)
		return
	var count := 1
	if "for each card drawn this way" in c:
		count = int(engine.get_meta("last_drawn_count")) if engine.has_meta("last_drawn_count") else 1
	if count <= 0:
		if on_done.is_valid(): on_done.call(true)
		return
	var step := [0]
	var _next_step := [Callable()]
	_next_step[0] = func():
		if step[0] >= count:
			if on_done.is_valid(): on_done.call(true)
			return
		step[0] += 1
		var hand_arr: Array = engine.hand_cards if owner_id == engine.local_player_id else engine.player_hands.get(owner_id, [])
		var perms_arr: Array = []
		for p in engine.battlefield_non_lands + engine.battlefield_lands:
			if is_instance_valid(p) and p.is_on_battlefield and engine.get_card_controller_id(p) == owner_id:
				perms_arr.append(p)
		var has_hand := not hand_arr.is_empty()
		var has_perm := not perms_arr.is_empty()
		if not has_hand and not has_perm:
			if on_done.is_valid(): on_done.call(true)
			return
		if owner_id == engine.local_player_id and has_hand and has_perm and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
			engine.hud_manager.open_choice_popup(
				"READ THE RUNES (%d/%d) — DISCARD OR SACRIFICE?" % [step[0], count],
				["Discard a Card", "Sacrifice a Permanent"],
				func(idx: int):
					if idx == 1:
						_handle_sacrifice("sacrifice a permanent", source, target, engine, owner_id, func(_ok): _next_step[0].call())
					else:
						_handle_discard("discard a card", target, engine, owner_id, func(_ok): _next_step[0].call())
			)
		elif has_hand:
			_handle_discard("discard a card", target, engine, owner_id, func(_ok): _next_step[0].call())
		else:
			_handle_sacrifice("sacrifice a permanent", source, target, engine, owner_id, func(_ok): _next_step[0].call())
	_next_step[0].call()

static func _handle_attach_any_number_auras(c: String, source: Node3D, engine: Node, owner_id: int, on_done: Callable) -> void:
	if not engine or not is_instance_valid(source) or not source.is_on_battlefield:
		if on_done.is_valid(): on_done.call(false)
		return
	var allow_bf := ("battlefield" in c)
	var allow_gy := ("graveyard" in c)
	var allow_hand := ("hand" in c)
	var _collect_cands := func() -> Array:
		var out: Array = []
		var seen := {}
		var _try_add := func(aura: Node3D, zone_lbl: String):
			if not is_instance_valid(aura) or seen.has(aura): return
			if not MagicRules.is_aura(aura.card_data): return
			if aura.get("attached_to") == source: return
			var ench_req: String = str(aura.parsed_abilities.get("enchant_target", "creature")) if ("parsed_abilities" in aura) else "creature"
			if not ench_req.is_empty() and not MagicRules.is_legal_target(source, ench_req, owner_id, aura):
				return
			seen[aura] = true
			out.append({"card": aura, "zone": zone_lbl})
		if allow_bf:
			for p in engine.battlefield_non_lands:
				_try_add.call(p, "Battlefield")
		if allow_hand:
			var h_arr: Array = engine.hand_cards if owner_id == engine.local_player_id else engine.player_hands.get(owner_id, [])
			for hc in h_arr:
				_try_add.call(hc, "Hand")
		if allow_gy:
			var g_arr: Array = engine.graveyard_stack if owner_id == engine.local_player_id else engine.player_graveyards.get(owner_id, [])
			for gc in g_arr:
				_try_add.call(gc, "Graveyard")
		return out
	var _attach_one := func(aura_node: Node3D):
		if not is_instance_valid(aura_node) or not is_instance_valid(source): return
		engine.graveyard_stack.erase(aura_node)
		engine.hand_cards.erase(aura_node)
		for p_z in [1, 2, 3, 4]:
			engine.player_graveyards.get(p_z, []).erase(aura_node)
			engine.player_hands.get(p_z, []).erase(aura_node)
		aura_node.set_meta("owner_id", owner_id)
		if aura_node.has_method("make_active"): aura_node.make_active(aura_node.card_data)
		engine.zone_manager.attach_card_to_creature(aura_node, source, false)

	if owner_id != engine.local_player_id:
		for entry in _collect_cands.call():
			var a_c: Node3D = entry["card"]
			var ol_a := str(MagicRules.get_card_attribute(a_c.card_data, "oracle_text", "")).to_lower()
			if not ("can't attack" in ol_a or "can't block" in ol_a or "loses all abilities" in ol_a or "gets -" in ol_a):
				_attach_one.call(a_c)
		if on_done.is_valid(): on_done.call(true)
		return

	var _prompt_next_aura := [Callable()]
	_prompt_next_aura[0] = func():
		var cands: Array = _collect_cands.call()
		if cands.is_empty() or not is_instance_valid(source) or not source.is_on_battlefield:
			if on_done.is_valid(): on_done.call(true)
			return
		var opts: Array[String] = []
		for entry in cands:
			var a_c: Node3D = entry["card"]
			opts.append("%s [%s]" % [str(a_c.card_data.get("name", "Aura")), str(entry["zone"])])
		opts.append("Done Attaching (Finish)")
		engine.hud_manager.open_choice_popup("ATTACH AURAS TO %s" % str(source.card_data.get("name", "Creature")).to_upper(), opts, func(idx: int):
			if idx >= 0 and idx < cands.size():
				_attach_one.call(cands[idx]["card"])
				_prompt_next_aura[0].call()
			else:
				if on_done.is_valid(): on_done.call(true)
		)
	_prompt_next_aura[0].call()

static func _handle_open_attraction(c: String, engine: Node, owner_id: int) -> void:
	if not engine or not ("player_attraction_decks" in engine): return
	var count := 1
	var w_map := {"two": 2, "three": 3, "four": 4, "five": 5}
	for wk in w_map.keys():
		if ("open " + wk + " ") in c:
			count = int(w_map[wk])
			break
	var nm := MagicRules.rx("open\\s+(\\d+)\\s+attraction").search(c)
	if nm: count = maxi(1, nm.get_string(1).to_int())
	var deck: Array = engine.player_attraction_decks.get(owner_id, [])
	for _i in range(count):
		if deck.is_empty(): break
		var attr_card: Node3D = deck.pop_front()
		if is_instance_valid(attr_card):
			attr_card.visible = true
			engine.zone_manager.move_to_battlefield_from_zone(attr_card, owner_id, false)

static func _handle_proliferate(engine: Node, owner_id: int, on_done: Callable) -> void:
	if not engine:
		on_done.call(true)
		return
	var candidates: Array = []
	for p_node in engine.battlefield_lands + engine.battlefield_non_lands:
		if not is_instance_valid(p_node): continue
		var has_pt: bool = "counter_amount" in p_node and int(p_node.counter_amount) != 0
		var has_named: bool = "custom_counters" in p_node and p_node.custom_counters is Dictionary and not (p_node.custom_counters as Dictionary).is_empty()
		if not has_pt and not has_named: continue
		var p_owner: int = engine.get_card_controller_id(p_node)
		var c_parts: Array[String] = []
		if has_pt:
			c_parts.append("%+d/%+d" % [int(p_node.counter_amount), int(p_node.counter_amount)])
		if has_named:
			for ck in p_node.custom_counters.keys():
				c_parts.append("%s:%d" % [str(ck), int(p_node.custom_counters[ck])])
		var def_sel: bool = (p_owner == owner_id and (not has_pt or int(p_node.counter_amount) > 0)) or (p_owner != owner_id and has_pt and int(p_node.counter_amount) < 0)
		candidates.append({
			"kind": "perm",
			"node": p_node,
			"label": "P%d %s (%s)" % [p_owner, str(p_node.card_data.get("name", "Permanent")), ", ".join(c_parts)],
			"default_selected": def_sel
		})
	for pid in [1, 2, 3, 4]:
		var pc_dict: Dictionary = engine.player_counters.get(pid, {})
		var p_parts: Array[String] = []
		for pk in pc_dict.keys():
			if int(pc_dict[pk]) > 0:
				p_parts.append("%s:%d" % [str(pk), int(pc_dict[pk])])
		if not p_parts.is_empty():
			var p_def: bool = (pid == owner_id) or (pid != owner_id and int(pc_dict.get("poison", 0)) > 0)
			candidates.append({
				"kind": "player",
				"pid": pid,
				"label": "Player P%d (%s)" % [pid, ", ".join(p_parts)],
				"default_selected": p_def
			})

	if candidates.is_empty():
		on_done.call(true)
		return

	var apply_chosen := func(chosen_list: Array):
		for item in chosen_list:
			if item.get("kind") == "perm":
				var pn: Node3D = item.get("node")
				if not is_instance_valid(pn): continue
				if "counter_amount" in pn and int(pn.counter_amount) != 0 and pn.has_method("modify_counters"):
					pn.modify_counters(1 if int(pn.counter_amount) > 0 else -1)
				if "custom_counters" in pn and pn.custom_counters is Dictionary:
					for ck in pn.custom_counters.keys():
						pn.modify_named_counter(str(ck), 1)
			elif item.get("kind") == "player":
				var t_pid: int = int(item.get("pid", 0))
				var d_pc: Dictionary = engine.player_counters.get(t_pid, {})
				for pk in d_pc.keys():
					if int(d_pc[pk]) > 0:
						engine.modify_player_counter(t_pid, str(pk), 1)
		on_done.call(true)

	if owner_id == engine.local_player_id and DisplayServer.get_name() != "headless" and engine.hud_manager and engine.hud_manager.has_method("open_proliferate_popup"):
		engine.hud_manager.open_proliferate_popup(candidates, apply_chosen)
	else:
		var ai_picks: Array = []
		for cand in candidates:
			if bool(cand.get("default_selected", false)):
				ai_picks.append(cand)
		apply_chosen.call(ai_picks)

static func _handle_earthbend(c: String, target: Variant, engine: Node, owner_id: int) -> void:
	if not engine: return
	var n := _extract_number(c, "earthbend ")
	var land_tgt: Node3D = null
	if target is Node3D and is_instance_valid(target) and (target as Node3D).is_on_battlefield and MagicRules.is_land((target as Node3D).card_data):
		land_tgt = target as Node3D
	else:
		for p in engine.battlefield_lands:
			if is_instance_valid(p) and p.is_on_battlefield and engine.get_card_controller_id(p) == owner_id and MagicRules.is_land(p.card_data):
				land_tgt = p; break
	if land_tgt == null:
		return
	land_tgt.set_meta("earthbent", true)
	land_tgt.set_meta("earthbent_owner_id", owner_id)
	land_tgt.set_meta("base_pt_override", Vector2i(0, 0))
	if "type_overrides" in land_tgt and not ("Creature" in land_tgt.type_overrides):
		land_tgt.type_overrides.append("Creature")
	var perm_kws: Array = land_tgt.get_meta("perm_granted_keywords") if land_tgt.has_meta("perm_granted_keywords") else []
	if not ("haste" in perm_kws):
		perm_kws.append("haste")
		land_tgt.set_meta("perm_granted_keywords", perm_kws)
	land_tgt.has_summoning_sickness = false
	if n > 0 and land_tgt.has_method("modify_counters"):
		land_tgt.modify_counters(n)
	engine.run_state_based_actions()
	if land_tgt.has_method("refresh_visual_status"):
		land_tgt.refresh_visual_status()
