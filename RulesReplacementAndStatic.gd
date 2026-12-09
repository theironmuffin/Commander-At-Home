class_name RulesReplacementAndStatic
extends RefCounted

# ==============================================================================
# UNIFIED REPLACEMENT EFFECTS (CR 614/616), STATIC PROHIBITION BUS (CR 613),
# EXPRESSION EVALUATOR, AND LAST KNOWN INFORMATION (CR 608.2h)
# ==============================================================================

static func snapshot_lki(card_node: Node3D, engine: Node) -> Dictionary:
	if card_node == null or not is_instance_valid(card_node):
		return {}
	var f_idx: int = int(card_node.get("active_face_index")) if "active_face_index" in card_node else 0
	var ctrl_id: int = engine.get_card_controller_id(card_node) if engine and engine.has_method("get_card_controller_id") else (int(card_node.get_meta("owner_id")) if card_node.has_meta("owner_id") else 1)
	var own_id: int = int(card_node.get_meta("owner_id")) if card_node.has_meta("owner_id") else ctrl_id
	var snap := {
		"name": str(card_node.card_data.get("name", "")),
		"power": int(card_node.dynamic_power) if "dynamic_power" in card_node else MagicRules.get_base_power(card_node.card_data, f_idx),
		"toughness": int(card_node.dynamic_toughness) if "dynamic_toughness" in card_node else MagicRules.get_base_toughness(card_node.card_data, f_idx),
		"cmc": int(float(card_node.card_data.get("cmc", 0.0))),
		"controller_id": ctrl_id,
		"owner_id": own_id,
		"type_line": MagicRules.get_card_type_line(card_node.card_data, f_idx).to_lower(),
		"colors": card_node.card_data.get("colors", []).duplicate(),
		"counters": int(card_node.get("counter_amount")) if "counter_amount" in card_node else 0,
		"is_commander": card_node.has_meta("is_commander") and bool(card_node.get_meta("is_commander"))
	}
	card_node.set_meta("_lki", snap)
	if engine:
		engine.set_meta("last_lki", snap)
		engine.set_meta("last_target_power", int(snap["power"]))
		engine.set_meta("last_target_controller_id", ctrl_id)
	return snap

static func get_lki(card_node: Variant, engine: Node = null) -> Dictionary:
	if card_node is Node3D and is_instance_valid(card_node):
		if bool(card_node.get("is_on_battlefield")):
			return snapshot_lki(card_node as Node3D, engine)
		if card_node.has_meta("_lki"):
			var d: Variant = card_node.get_meta("_lki")
			if d is Dictionary: return d
	if engine and engine.has_meta("last_lki"):
		var d2: Variant = engine.get_meta("last_lki")
		if d2 is Dictionary: return d2
	return {}

# --- REPLACEMENT EFFECTS (CR 614) ---

static func resolve_replacement_chain(base_val: int, candidates: Array[Dictionary], maximize_for_affected: bool) -> int:
	# CR 614.5: Each replacement effect applies at most once per event (dedup by source_id)
	# CR 616.1: Affected player chooses order (maximize beneficial tokens/counters; minimize incoming damage)
	var val := base_val
	var applied_ids := {}
	var unique_cands: Array[Dictionary] = []
	for cand in candidates:
		var sid: int = int(cand.get("id", 0))
		if sid != 0 and applied_ids.has(sid):
			continue
		if sid != 0:
			applied_ids[sid] = true
		unique_cands.append(cand)
	for cand in unique_cands:
		if str(cand.get("kind", "")) == "prevent":
			return 0
	# Order: if maximizing (tokens/counters), apply +add before *mult before /halve;
	# if minimizing (damage taken), apply *mult before +add before /halve.
	var adds: Array[Dictionary] = []
	var mults: Array[Dictionary] = []
	var halves: Array[Dictionary] = []
	for cand in unique_cands:
		var k: String = str(cand.get("kind", ""))
		if k == "add": adds.append(cand)
		elif k == "mult": mults.append(cand)
		elif k == "halve": halves.append(cand)
	var ordered: Array[Dictionary] = []
	if maximize_for_affected:
		ordered.append_array(adds)
		ordered.append_array(mults)
		ordered.append_array(halves)
	else:
		ordered.append_array(mults)
		ordered.append_array(adds)
		ordered.append_array(halves)
	for c_item in ordered:
		var k2: String = str(c_item.get("kind", ""))
		var v2: int = int(c_item.get("val", 0))
		if k2 == "add": val += v2
		elif k2 == "mult": val *= v2
		elif k2 == "halve": val = int(floor(float(val) / 2.0))
	return maxi(0, val)

static func apply_token_replacements(base_count: int, controller_id: int, engine: Node) -> int:
	if base_count <= 0 or not engine:
		return base_count
	var cands: Array[Dictionary] = []
	for p in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		if engine.get_card_controller_id(p) != controller_id: continue
		var ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if "would create one or more tokens" in ol or "would create a token" in ol:
			if "three times that many" in ol:
				cands.append({"id": p.get_instance_id(), "kind": "mult", "val": 3})
			elif "twice that many" in ol:
				cands.append({"id": p.get_instance_id(), "kind": "mult", "val": 2})
			elif "plus an additional" in ol or "create that many plus one" in ol:
				cands.append({"id": p.get_instance_id(), "kind": "add", "val": 1})
	return resolve_replacement_chain(base_count, cands, true)

static func apply_counter_replacements(target_card: Node3D, counter_type: String, base_count: int, engine: Node) -> int:
	if base_count <= 0 or not is_instance_valid(target_card) or not engine:
		return base_count
	var tgt_ctrl: int = engine.get_card_controller_id(target_card)
	var is_plus_one: bool = (counter_type == "+1/+1" or counter_type.is_empty())
	var cands: Array[Dictionary] = []
	for p in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		var p_ctrl: int = engine.get_card_controller_id(p)
		var ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if ("would put one or more" in ol or ("one or more" in ol and "would be put" in ol)) and "counter" in ol:
			var scope_ok := (p_ctrl == tgt_ctrl) or ("permanents you control" in ol and p_ctrl == tgt_ctrl) or ("a permanent" in ol and not ("you control" in ol))
			if not scope_ok: continue
			if "+1/+1" in ol and not is_plus_one: continue
			if "plus one" in ol or "that many plus one" in ol:
				cands.append({"id": p.get_instance_id(), "kind": "add", "val": 1})
			if "twice that many" in ol:
				cands.append({"id": p.get_instance_id(), "kind": "mult", "val": 2})
		elif "half that many" in ol and "counter" in ol and "opponent" in ol and p_ctrl != tgt_ctrl:
			cands.append({"id": p.get_instance_id(), "kind": "halve", "val": 2})
	return resolve_replacement_chain(base_count, cands, true)

static func apply_damage_replacements(source: Variant, target: Variant, base_dmg: int, is_combat: bool, engine: Node) -> int:
	if base_dmg <= 0 or not engine:
		return base_dmg
	var src_ctrl: int = engine.get_card_owner_id(source) if (source is Node3D and is_instance_valid(source)) else -1
	var src_is_red := false
	if source is Node3D and is_instance_valid(source):
		src_is_red = "R" in (source.card_data.get("colors", []) as Array)
	var cands: Array[Dictionary] = []
	for p in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		var p_ctrl: int = engine.get_card_controller_id(p)
		var ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if "would deal damage" in ol or "would deal combat damage" in ol or "would deal noncombat damage" in ol:
			if "combat damage" in ol and not ("noncombat" in ol) and not is_combat: continue
			if "noncombat damage" in ol and is_combat: continue
			if "source you control" in ol and p_ctrl != src_ctrl: continue
			if "red source you control" in ol and (p_ctrl != src_ctrl or not src_is_red): continue
			if "triple that damage" in ol:
				cands.append({"id": p.get_instance_id(), "kind": "mult", "val": 3})
			elif "double that damage" in ol:
				cands.append({"id": p.get_instance_id(), "kind": "mult", "val": 2})
			elif "that much damage plus " in ol:
				var bonus := AbilityResolver._extract_number(ol, "that much damage plus ")
				cands.append({"id": p.get_instance_id(), "kind": "add", "val": bonus})
		if not MagicRules.is_damage_unpreventable(source, engine):
			if target is Node3D and is_instance_valid(target) and engine.get_card_controller_id(target) == p_ctrl:
				if "prevent all combat damage that would be dealt to" in ol and is_combat:
					cands.append({"id": p.get_instance_id(), "kind": "prevent", "val": 0})
				elif "prevent all damage that would be dealt to" in ol:
					cands.append({"id": p.get_instance_id(), "kind": "prevent", "val": 0})
	return resolve_replacement_chain(base_dmg, cands, false)

static func should_exile_instead_of_graveyard(card_node: Node3D, engine: Node) -> bool:
	if not is_instance_valid(card_node) or not engine:
		return false
	if card_node.has_meta("exile_on_death_until_eot") and bool(card_node.get_meta("exile_on_death_until_eot")):
		return true
	if card_node.has_method("get_named_counter") and card_node.get_named_counter("finality") > 0 and bool(card_node.get("is_on_battlefield")):
		return true
	var c_owner: int = engine.get_card_owner_id(card_node)
	for p in engine.battlefield_lands + engine.battlefield_non_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield or p == card_node: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		var p_ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if ("would be put into a graveyard" in p_ol or "would be put into an opponent's graveyard" in p_ol or "would die" in p_ol) and "exile it instead" in p_ol:
			var p_ctrl: int = engine.get_card_controller_id(p)
			if "opponent's graveyard" in p_ol and c_owner == p_ctrl: continue
			if "nontoken" in p_ol and bool(card_node.get("is_token")): continue
			return true
	return false

# --- STATIC PROHIBITION BUS (CR 613) ---

static func can_cast_spell(card_data: Dictionary, from_zone: String, caster_id: int, engine: Node) -> Dictionary:
	if not engine:
		return {"allowed": true, "reason": ""}
	if engine.has_method("is_split_second_on_stack") and engine.is_split_second_on_stack():
		return {"allowed": false, "reason": "Split Second prevents casting spells while on the stack"}
	var tl := MagicRules.get_card_type_line(card_data).to_lower()
	var is_creat := "creature" in tl
	var active_pid: int = engine.turn_manager.active_player_id if engine.turn_manager else caster_id
	var cast_cnt: int = int(engine.spells_cast_by_player_this_turn.get(caster_id, 0)) if "spells_cast_by_player_this_turn" in engine else 0
	var noncreat_cnt: int = int(engine.noncreature_spells_cast_by_player_this_turn.get(caster_id, 0)) if "noncreature_spells_cast_by_player_this_turn" in engine else 0

	for p in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		var p_ctrl: int = engine.get_card_controller_id(p)
		var ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if "can't cast spells from anywhere other than their hands" in ol and p_ctrl != caster_id and from_zone != "hand":
			return {"allowed": false, "reason": "%s prevents casting from %s" % [str(p.card_data.get("name", "Stax")), from_zone]}
		if "can't cast spells from graveyards or libraries" in ol and (from_zone == "graveyard" or from_zone == "library"):
			return {"allowed": false, "reason": "%s prevents casting from %s" % [str(p.card_data.get("name", "Stax")), from_zone]}
		if "opponents can't cast spells" in ol and "during your turn" in ol and p_ctrl != caster_id and active_pid == p_ctrl:
			return {"allowed": false, "reason": "%s prevents opponents from casting during their turn" % str(p.card_data.get("name", "Stax"))}
		if "each player can't cast more than one spell each turn" in ol and cast_cnt >= 1:
			return {"allowed": false, "reason": "%s limits players to 1 spell per turn" % str(p.card_data.get("name", "Rule of Law"))}
		if "each player can't cast more than one noncreature spell each turn" in ol and not is_creat and noncreat_cnt >= 1:
			return {"allowed": false, "reason": "%s limits players to 1 noncreature spell per turn" % str(p.card_data.get("name", "Deafening Silence"))}
	return {"allowed": true, "reason": ""}

static func can_player_draw_more(pid: int, draws_this_turn: int, engine: Node) -> bool:
	if not engine: return true
	for p in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		var p_ctrl: int = engine.get_card_controller_id(p)
		var ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if "players can't draw cards" in ol:
			return false
		if ("your opponents can't draw cards" in ol or "opponents can't draw cards" in ol) and p_ctrl != pid:
			return false
		if ("each opponent can't draw more than one card each turn" in ol or "your opponents can't draw more than one card each turn" in ol) and p_ctrl != pid and draws_this_turn >= 1:
			return false
		if "each player can't draw more than one card each turn" in ol and draws_this_turn >= 1:
			return false
	return true

static func can_player_gain_life(pid: int, engine: Node) -> bool:
	if not engine: return true
	if "Life Locked" in engine.player_statuses.get(pid, []):
		return false
	for p in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		var p_ctrl: int = engine.get_card_controller_id(p)
		var ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if "players can't gain life" in ol:
			return false
		if ("your opponents can't gain life" in ol or "opponents can't gain life" in ol) and p_ctrl != pid:
			return false
	return true

static func can_enter_from_zone(card_node: Node3D, from_zone: String, engine: Node) -> bool:
	if not is_instance_valid(card_node) or not engine: return true
	if from_zone != "graveyard" and from_zone != "library": return true
	var is_creat := MagicRules.is_creature(card_node.card_data, 0, card_node)
	if not is_creat: return true
	for p in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		var ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if "creature cards in graveyards and libraries can't enter the battlefield" in ol or "creatures can't enter the battlefield from graveyards or libraries" in ol:
			return false
		if from_zone == "graveyard" and "creatures can't enter the battlefield from graveyards" in ol:
			return false
		if from_zone == "library" and "creatures can't enter the battlefield from libraries" in ol:
			return false
	return true
	return true

static func are_etb_triggers_suppressed(entering_card: Node3D, engine: Node) -> bool:
	if not is_instance_valid(entering_card) or not engine:
		return false
	var is_creat := MagicRules.is_creature(entering_card.card_data, 0, entering_card)
	for p in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		var ol := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		if "creatures entering don't cause abilities to trigger" in ol and is_creat:
			return true
		if "permanents entering don't cause abilities to trigger" in ol:
			return true
		if "artifacts or creatures entering don't cause abilities to trigger" in ol and (is_creat or "artifact" in MagicRules.get_card_type_line(entering_card.card_data).to_lower()):
			return true
	return false

# --- GENERIC EXPRESSION EVALUATOR ---

static func evaluate_expression(expr: String, source: Variant, target: Variant, engine: Node, owner_id: int) -> int:
	var c := expr.to_lower()
	if "that much" in c or "that many" in c:
		if engine and engine.has_meta("trigger_event_amount"):
			return maxi(1, int(engine.get_meta("trigger_event_amount")))
	if "its power" in c or "source's power" in c or "this creature's power" in c or "'s power" in c:
		var lki_t := get_lki(target, engine)
		if not lki_t.is_empty() and lki_t.has("power"):
			return maxi(0, int(lki_t["power"]))
		if source is Node3D and is_instance_valid(source) and "dynamic_power" in source:
			return maxi(0, int(source.dynamic_power))
	if "its toughness" in c or "source's toughness" in c or "this creature's toughness" in c or "'s toughness" in c:
		if source is Node3D and is_instance_valid(source) and "dynamic_toughness" in source:
			return maxi(0, int(source.dynamic_toughness))
		var lki_tou := get_lki(target, engine)
		if not lki_tou.is_empty() and lki_tou.has("toughness"):
			return maxi(0, int(lki_tou["toughness"]))
	if "devotion to " in c and engine:
		return MagicRules.get_devotion(owner_id, MagicRules.parse_devotion_colors(c), engine)
	if "its mana value" in c or "mana value" in c:
		var lki_m := get_lki(target, engine)
		if not lki_m.is_empty():
			return maxi(0, int(lki_m.get("cmc", 0)))
	if not engine:
		return 0
	if "cards in your hand" in c:
		return engine.hand_cards.size() if owner_id == engine.local_player_id else (engine.player_hands.get(owner_id, []) as Array).size()
	if "your life total" in c:
		return maxi(0, int(engine.player_life.get(owner_id, 0)))
	if "number of opponents" in c or "for each opponent" in c:
		var opps := 0
		for pid in [1, 2, 3, 4]:
			if pid != owner_id and not engine.is_player_eliminated(pid): opps += 1
		return opps
	if "cards in your graveyard" in c:
		var gy: Array = engine.graveyard_stack if owner_id == engine.local_player_id else engine.player_graveyards.get(owner_id, [])
		return gy.size()
	if "counters on" in c and source is Node3D and is_instance_valid(source) and "counter_amount" in source:
		return maxi(0, int(source.counter_amount))
	if "the number of " in c:
		var total_cnt := 0
		var sub_exprs := c.split(" plus ")
		for sub_e in sub_exprs:
			var se := sub_e.strip_edges()
			var only_yours := "you control" in se or ((not "opponents control" in se) and ("you control" in c))
			var only_opps := "opponents control" in se
			for p in engine.battlefield_lands + engine.battlefield_non_lands:
				if not is_instance_valid(p) or not p.is_on_battlefield: continue
				var p_ctrl: int = engine.get_card_controller_id(p)
				if only_yours and p_ctrl != owner_id: continue
				if only_opps and p_ctrl == owner_id: continue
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
	return 0

static func apply_life_gain_replacements(pid: int, base_amount: int, engine: Node) -> int:
	if base_amount <= 0 or not engine:
		return base_amount
	var cands: Array[Dictionary] = []
	for p in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		var p_ctrl: int = engine.get_card_controller_id(p)
		var ol := OracleParser.get_active_oracle_text_for_permanent(p).to_lower()
		if ("would gain life" in ol and "loses that much life instead" in ol) and p_ctrl != pid:
			return -base_amount
		if "would gain life" in ol and "twice that much life instead" in ol and p_ctrl == pid:
			cands.append({"id": p.get_instance_id(), "kind": "mult", "val": 2})
	return resolve_replacement_chain(base_amount, cands, true)
