class_name MagicRules
extends RefCounted

const RULES_TEXT_KEYS := ["name", "type_line", "oracle_text"]

static func get_layout(card_data: Dictionary) -> String:
	return str(card_data.get("layout", "normal")).to_lower()

static func has_multiple_faces(card_data: Dictionary) -> bool:
	var faces = card_data.get("card_faces", [])
	return faces is Array and faces.size() >= 2

static func get_face_data(card_data: Dictionary, face_index: int = 0) -> Dictionary:
	var faces = card_data.get("card_faces", [])
	if faces is Array and face_index >= 0 and face_index < faces.size() and faces[face_index] is Dictionary:
		return faces[face_index]
	return card_data

static func is_room(card_data: Dictionary) -> bool:
	return "room" in get_card_type_line(card_data, 0).to_lower()

static func is_split(card_data: Dictionary) -> bool:
	return get_layout(card_data) == "split" and not is_room(card_data)

static func is_adventure(card_data: Dictionary) -> bool:
	return get_layout(card_data) == "adventure"

static func is_omen(card_data: Dictionary) -> bool:
	return "omen" in get_card_type_line(card_data, 1).to_lower()

static func is_modal_dfc(card_data: Dictionary) -> bool:
	return get_layout(card_data) == "modal_dfc"

static func is_transform(card_data: Dictionary) -> bool:
	var l := get_layout(card_data)
	return l == "transform" or l == "flip"

static func is_attraction(card_data: Dictionary, face_index: int = 0) -> bool:
	return "attraction" in get_card_type_line(card_data, face_index).to_lower()

static func is_battle(card_data: Dictionary, face_index: int = 0) -> bool:
	return "battle" in get_card_type_line(card_data, face_index).to_lower()

static func is_siege(card_data: Dictionary, face_index: int = 0) -> bool:
	var tl := get_card_type_line(card_data, face_index).to_lower()
	return "battle" in tl and "siege" in tl

static func is_meld(card_data: Dictionary) -> bool:
	return get_layout(card_data) == "meld"

static func is_aura(card_data: Dictionary, face_index: int = 0) -> bool:
	return "aura" in get_card_type_line(card_data, face_index).to_lower()

static func is_equipment(card_data: Dictionary, face_index: int = 0) -> bool:
	return "equipment" in get_card_type_line(card_data, face_index).to_lower()

static func get_card_type_line(card_data: Dictionary, face_index: int = 0) -> String:
	if has_multiple_faces(card_data):
		var f := get_face_data(card_data, face_index)
		var ft := str(f.get("type_line", ""))
		if not ft.is_empty():
			return ft
	return str(card_data.get("type_line", ""))

static func get_card_combined_text(card_data: Dictionary) -> String:
	var builder := PackedStringArray()
	for key in RULES_TEXT_KEYS:
		if card_data.has(key) and card_data[key] != null:
			builder.append(str(card_data[key]).to_lower())

	if card_data.get("card_faces") is Array:
		for face in card_data["card_faces"]:
			if face is Dictionary:
				for key in RULES_TEXT_KEYS:
					if face.has(key) and face[key] != null:
						builder.append(str(face[key]).to_lower())

	return " ".join(builder).replace("\n", " ").replace("\r", " ")

static func has_text_condition(card_data: Dictionary, query: String) -> bool:
	return query.to_lower() in get_card_combined_text(card_data)

static var _RX_CACHE: Dictionary = {}

static func sanitize_meta_key(raw_key: String) -> String:
	return rx("[^A-Za-z0-9_]").sub(raw_key, "_", true)

static func rx(pattern: String) -> RegEx:
	var cached: Variant = _RX_CACHE.get(pattern, null)
	if cached is RegEx:
		return cached as RegEx
	var nr := RegEx.new()
	nr.compile(pattern)
	if _RX_CACHE.size() > 512:
		_RX_CACHE.clear()
	_RX_CACHE[pattern] = nr
	return nr

static func get_card_attribute(card_data: Dictionary, attribute_key: String, default = null, face_index: int = 0):
	if has_multiple_faces(card_data):
		var face := get_face_data(card_data, face_index)
		if face.has(attribute_key) and face[attribute_key] != null and str(face[attribute_key]) != "":
			return face[attribute_key]

	if card_data.has(attribute_key) and card_data[attribute_key] != null:
		return card_data[attribute_key]

	return default

static func is_planeswalker(card_data: Dictionary, face_index: int = 0) -> bool:
	return "planeswalker" in get_card_type_line(card_data, face_index).to_lower()

static func is_saga(card_data: Dictionary, face_index: int = 0) -> bool:
	return "saga" in get_card_type_line(card_data, face_index).to_lower()

static func has_changeling(card_data: Dictionary, face_index: int = 0, card_node: Node = null) -> bool:
	if card_node != null and is_instance_valid(card_node) and "has_changeling" in card_node and bool(card_node.has_changeling):
		return true
	var ot := str(get_card_attribute(card_data, "oracle_text", "", face_index)).to_lower()
	return "changeling" in ot or "is every creature type" in ot or "are every creature type" in ot

static func get_effective_type_line(card_data: Dictionary, face_index: int = 0, card_node: Node = null) -> String:
	var raw_tl := get_card_type_line(card_data, face_index)
	if card_node == null or not is_instance_valid(card_node):
		return raw_tl
	var parts := raw_tl.split("—")
	var main_types: Array[String] = []
	for w in parts[0].strip_edges().split(" ", false):
		main_types.append(w.strip_edges())
	var sub_types: Array[String] = []
	if parts.size() > 1:
		for sw in parts[1].strip_edges().split(" ", false):
			sub_types.append(sw.strip_edges())
	var t_rep := str(card_node.get("type_replace")) if "type_replace" in card_node else ""
	if t_rep.is_empty() and card_node.has_meta("temp_type_replace"):
		t_rep = str(card_node.get_meta("temp_type_replace"))
	if t_rep.is_empty() and card_node.has_meta("perm_type_replace"):
		t_rep = str(card_node.get_meta("perm_type_replace"))
	if not t_rep.is_empty():
		sub_types.clear()
		for rw in t_rep.split(" ", false):
			sub_types.append(rw.strip_edges().capitalize())
	var rem_list: Array[String] = []
	if "type_removals" in card_node:
		for r in card_node.type_removals: rem_list.append(str(r).to_lower())
	for r_meta in ["perm_removed_types", "temp_removed_types"]:
		if card_node.has_meta(r_meta) and card_node.get_meta(r_meta) is Array:
			for rm in card_node.get_meta(r_meta): rem_list.append(str(rm).to_lower())
	if not rem_list.is_empty():
		var new_main: Array[String] = []
		for mt in main_types:
			if not (mt.to_lower() in rem_list): new_main.append(mt)
		main_types = new_main
		var new_sub: Array[String] = []
		for st in sub_types:
			if not (st.to_lower() in rem_list): new_sub.append(st)
		sub_types = new_sub
	var add_pool: Array[String] = []
	if "type_overrides" in card_node:
		for ov in card_node.type_overrides: add_pool.append(str(ov))
	for a_meta in ["perm_added_types", "temp_added_types"]:
		if card_node.has_meta(a_meta) and card_node.get_meta(a_meta) is Array:
			for am in card_node.get_meta(a_meta): add_pool.append(str(am))
	var core_types := ["artifact", "creature", "enchantment", "land", "planeswalker", "battle", "instant", "sorcery", "kindred", "legendary", "snow", "basic"]
	for ad in add_pool:
		var ad_c := ad.strip_edges().capitalize()
		var ad_l := ad_c.to_lower()
		if ad_l in rem_list: continue
		if ad_l in core_types:
			if not (ad_c in main_types): main_types.append(ad_c)
		else:
			if not (ad_c in sub_types): sub_types.append(ad_c)
	var res := " ".join(main_types)
	if not sub_types.is_empty():
		res += " — " + " ".join(sub_types)
	return res

static func get_effective_color_words(card_data: Dictionary, face_index: int = 0, card_node: Node = null) -> Array[String]:
	var ot := str(get_card_attribute(card_data, "oracle_text", "", face_index)).to_lower()
	if "devoid" in ot:
		return []
	var color_names := {"W": "white", "U": "blue", "B": "black", "R": "red", "G": "green"}
	var out: Array[String] = []
	var replaced := false
	if card_node != null and is_instance_valid(card_node):
		for c_rep_meta in ["temp_color_replace", "perm_color_replace"]:
			if card_node.has_meta(c_rep_meta) and card_node.get_meta(c_rep_meta) is Array:
				replaced = true
				out.clear()
				for cw in card_node.get_meta(c_rep_meta):
					var cwl := str(cw).to_lower()
					if cwl != "colorless" and not (cwl in out): out.append(cwl)
		if not replaced and "color_replace" in card_node and not card_node.color_replace.is_empty():
			replaced = true
			out.clear()
			for cw in card_node.color_replace:
				var cwl := str(cw).to_lower()
				if cwl != "colorless" and not (cwl in out): out.append(cwl)
	if not replaced:
		var raw_cols: Variant = get_card_attribute(card_data, "colors", [], face_index)
		if raw_cols is Array:
			for c in (raw_cols as Array):
				var cn := str(color_names.get(str(c).to_upper(), "")).to_lower()
				if not cn.is_empty() and not (cn in out): out.append(cn)
	if card_node != null and is_instance_valid(card_node):
		if "color_overrides" in card_node:
			for co in card_node.color_overrides:
				var col := str(co).to_lower()
				if col != "colorless" and not (col in out): out.append(col)
		for a_cm in ["perm_added_colors", "temp_added_colors"]:
			if card_node.has_meta(a_cm) and card_node.get_meta(a_cm) is Array:
				for co in card_node.get_meta(a_cm):
					var col := str(co).to_lower()
					if col != "colorless" and not (col in out): out.append(col)
		if "color_removals" in card_node:
			for cr in card_node.color_removals:
				out.erase(str(cr).to_lower())
	return out

static func is_creature(card_data: Dictionary, face_index: int = 0, card_node: Node = null) -> bool:
	if card_node != null and is_instance_valid(card_node) and bool(card_node.get("is_face_down")):
		return true
	if card_node != null and is_instance_valid(card_node) and bool(card_node.get("is_on_battlefield")) and card_node.has_method("has_keyword") and bool(card_node.has_keyword("living metal")):
		var eng_lm: Node = card_node.get_tree().current_scene if card_node.is_inside_tree() and card_node.get_tree() else null
		if eng_lm and "turn_manager" in eng_lm and eng_lm.turn_manager and eng_lm.has_method("get_card_controller_id"):
			if int(eng_lm.turn_manager.active_player_id) == int(eng_lm.get_card_controller_id(card_node)):
				return true
	if card_node != null and is_instance_valid(card_node) and "type_removals" in card_node:
		for rem_t in card_node.type_removals:
			if str(rem_t).to_lower() == "creature":
				return false
	if "creature" in get_card_type_line(card_data, face_index).to_lower():
		return true
	if card_node != null and is_instance_valid(card_node) and "type_overrides" in card_node:
		for ov in card_node.type_overrides:
			if str(ov).to_lower() == "creature":
				return true
	return false

static func parse_devotion_colors(text_lower: String) -> Array[String]:
	var cols: Array[String] = []
	var dev_idx := text_lower.find("devotion to ")
	var sub := text_lower.substr(dev_idx + 12) if dev_idx != -1 else text_lower
	for stop_w in [" is ", " are ", ".", ",", "\n"]:
		var sp := sub.find(stop_w)
		if sp != -1: sub = sub.substr(0, sp)
	var cmap := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}
	for cname in cmap.keys():
		if cname in sub and not (cmap[cname] in cols):
			cols.append(cmap[cname])
	return cols

static func get_devotion(player_id: int, color_codes: Array[String], engine: Node) -> int:
	if not engine or color_codes.is_empty(): return 0
	var total := 0
	var sym_rx := rx("\\{([^\\}]+)\\}")
	for p in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(p) or not bool(p.get("is_on_battlefield")): continue
		if p.has_meta("phased_out") and bool(p.get_meta("phased_out")): continue
		if engine.get_card_controller_id(p) != player_id: continue
		var mc := str(get_card_attribute(p.card_data, "mana_cost", ""))
		if mc.is_empty(): continue
		for m in sym_rx.search_all(mc):
			var inner := m.get_string(1).to_upper()
			var parts := inner.split("/")
			var matched := false
			for pt in parts:
				if pt in color_codes:
					matched = true
					break
			if matched:
				total += 1
	return total

static func is_land(card_data: Dictionary, face_index: int = 0) -> bool:
	return "land" in get_card_type_line(card_data, face_index).to_lower()

static func can_cast_at_instant_speed(card_data: Dictionary, face_index: int, caster_id: int, engine: Node) -> bool:
	if is_instant_speed(card_data, face_index):
		return true
	if not engine:
		return false
	var tl := get_card_type_line(card_data, face_index).to_lower()
	for perm in engine.battlefield_lands + engine.battlefield_non_lands:
		if not is_instance_valid(perm) or not bool(perm.get("is_on_battlefield")): continue
		if engine.get_card_owner_id(perm) != caster_id: continue
		var oracle := str(get_card_attribute(perm.card_data, "oracle_text", "")).to_lower()
		if "as though they had flash" in oracle or "as though it had flash" in oracle:
			if "creature spells" in oracle and not ("creature" in tl): continue
			if "artifact spells" in oracle and not ("artifact" in tl): continue
			if "enchantment spells" in oracle and not ("enchantment" in tl): continue
			if "sorcery spells" in oracle and not ("sorcery" in tl): continue
			if "legendary spells" in oracle and not ("legendary" in tl): continue
			if "historic spells" in oracle and not ("legendary" in tl or "artifact" in tl or "saga" in tl): continue
			return true
	return false

static func is_instant_speed(card_data: Dictionary, face_index: int = 0) -> bool:
	var type_line := get_card_type_line(card_data, face_index).to_lower()
	if "instant" in type_line:
		return true
	var oracle := str(get_card_attribute(card_data, "oracle_text", "", face_index)).to_lower()
	var flash_rx := MagicRules.rx("(?:^|\\n|,\\s*)flash(?:\\s*(?:\\(|,|$|\\n))")
	return flash_rx.search(oracle) != null

static func get_base_power(card_data: Dictionary, face_index: int = 0) -> int:
	var raw := str(get_card_attribute(card_data, "power", "0", face_index)).strip_edges()
	return raw.to_int() if raw.is_valid_int() else 0

static func get_base_toughness(card_data: Dictionary, face_index: int = 0) -> int:
	var raw := str(get_card_attribute(card_data, "toughness", "0", face_index)).strip_edges()
	return raw.to_int() if raw.is_valid_int() else 0

static func count_legal_targets(requirement: String, caster_id: int, engine: Node, source_card: Node3D = null) -> int:
	if engine == null: return 99
	var req_l := requirement.to_lower().strip_edges()
	if req_l.is_empty(): return 99
	var cnt := 0
	var is_perm_word := ("permanent" in req_l or "creature" in req_l or "artifact" in req_l or "enchantment" in req_l or "planeswalker" in req_l or "land" in req_l)
	if ("opponent" in req_l or "player" in req_l) and not ("graveyard" in req_l) and not is_perm_word:
		for pid in [1, 2, 3, 4]:
			if int(engine.player_life.get(pid, 0)) <= 0: continue
			if "opponent" in req_l and not ("player" in req_l) and pid == caster_id: continue
			cnt += 1
		return cnt
	if "graveyard" in req_l:
		var pools: Array = [engine.graveyard_stack]
		for pk in engine.player_graveyards.keys(): pools.append(engine.player_graveyards[pk])
		for pl in pools:
			for c in pl:
				if is_legal_target(c, requirement, caster_id, source_card): cnt += 1
		return cnt
	if "exile" in req_l:
		var ex_pools: Array = [engine.exile_stack]
		for pk in engine.player_exile.keys(): ex_pools.append(engine.player_exile[pk])
		for pl in ex_pools:
			for c in pl:
				if is_legal_target(c, requirement, caster_id, source_card): cnt += 1
		return cnt
	if "spell" in req_l:
		for s in engine.active_stack:
			if is_legal_target(s, requirement, caster_id, source_card): cnt += 1
		if not (is_perm_word and " or " in req_l):
			return cnt
	for p in engine.battlefield_non_lands + engine.battlefield_lands:
		if is_legal_target(p, requirement, caster_id, source_card): cnt += 1
	return cnt

static func is_legal_target(target_node: Variant, requirement: String, caster_id: int, source_card: Node3D = null) -> bool:
	var req_check := requirement.to_lower().strip_edges()
	if target_node is int:
		var pid := int(target_node)
		if pid < 1 or pid > 4: return false
		if req_check.is_empty() or "any target" in req_check or "player" in req_check or "opponent" in req_check:
			if "opponent" in req_check and not ("player" in req_check) and pid == caster_id:
				return false
			var eng_ref: Node = null
			if source_card != null and is_instance_valid(source_card):
				var cur_p: Node = source_card.get_parent()
				while cur_p != null:
					if "battlefield_non_lands" in cur_p:
						eng_ref = cur_p
						break
					cur_p = cur_p.get_parent()
				if eng_ref == null and source_card.get_tree() != null:
					eng_ref = source_card.get_tree().current_scene
			if eng_ref != null:
				if player_has_shroud(pid, eng_ref):
					return false
				if pid != caster_id and player_has_hexproof(pid, eng_ref):
					return false
			return true
		return false
	if not (target_node is Node3D) or not is_instance_valid(target_node):
		return false
	if "graveyard" in req_check or "exile" in req_check:
		if bool(target_node.get("is_on_battlefield")):
			return false
		var g_owner: int = int(target_node.get_meta("owner_id")) if target_node.has_meta("owner_id") else 1
		if "your graveyard" in req_check and g_owner != caster_id: return false
		if "opponent" in req_check and g_owner == caster_id: return false
		var f_i: int = int(target_node.get("active_face_index")) if "active_face_index" in target_node else 0
		var g_tl := get_card_type_line(target_node.card_data, f_i).to_lower()
		if "creature" in req_check and not ("creature" in g_tl): return false
		if "artifact" in req_check and not ("artifact" in g_tl): return false
		if "enchantment" in req_check and not ("enchantment" in g_tl): return false
		if "instant" in req_check and not ("instant" in g_tl): return false
		if "sorcery" in req_check and not ("sorcery" in g_tl): return false
		if "land" in req_check and not ("land" in g_tl): return false
		if "mana value " in req_check:
			var mv_rx_g := MagicRules.rx("mana value (\\d+) or (less|greater)")
			var mv_m_g := mv_rx_g.search(req_check)
			if mv_m_g:
				var mv_lim_g := mv_m_g.get_string(1).to_int()
				var cmc_v_g := int(float(target_node.card_data.get("cmc", 0.0)))
				if mv_m_g.get_string(2) == "less" and cmc_v_g > mv_lim_g: return false
				if mv_m_g.get_string(2) == "greater" and cmc_v_g < mv_lim_g: return false
		return true
	var allows_bf_perm: bool = (" or " in req_check) and ("creature" in req_check or "permanent" in req_check or "artifact" in req_check or "enchantment" in req_check or "planeswalker" in req_check or "land" in req_check)
	if "spell" in req_check and (not allows_bf_perm or not bool(target_node.get("is_on_battlefield"))):
		if bool(target_node.get("is_on_battlefield")) or source_card == target_node:
			return false
		var f_idx: int = int(target_node.get("active_face_index")) if "active_face_index" in target_node else 0
		var tl := get_card_type_line(target_node.card_data, f_idx).to_lower()
		if "noncreature" in req_check and "creature" in tl: return false
		var allowed_types: Array[String] = []
		for t_kw in ["creature", "artifact", "enchantment", "instant", "sorcery", "planeswalker"]:
			if t_kw in req_check and not ("non" + t_kw in req_check):
				allowed_types.append(t_kw)
		if not allowed_types.is_empty():
			var matched_type := false
			for at in allowed_types:
				if at in tl:
					matched_type = true
					break
			if not matched_type: return false
		return true
	if not bool(target_node.get("is_on_battlefield")) or (target_node.has_meta("phased_out") and bool(target_node.get_meta("phased_out"))):
		return false
	if source_card != null and target_node == source_card and "another" in requirement.to_lower():
		return false

	# Protection blocks targeting from matching sources
	if source_card != null and has_protection_from(target_node, source_card):
		return false

	# Shroud blocks all targeting; Hexproof / Hexproof from [X] blocks opponents
	if target_node.has_method("has_keyword"):
		if bool(target_node.has_keyword("shroud")):
			return false
		var target_owner: int = int(target_node.get_meta("owner_id")) if target_node.has_meta("owner_id") else 1
		if bool(target_node.has_keyword("hexproof")) and target_owner != caster_id:
			return false
		if target_owner != caster_id and source_card != null and has_hexproof_from(target_node, source_card):
			return false

	var req := requirement.to_lower().strip_edges()
	if allows_bf_perm:
		req = req.replace("spell or ", "").replace(" or spell", "").strip_edges()
	if req.is_empty():
		return true

	var t_owner: int = int(target_node.get("layer_controller_id")) if ("layer_controller_id" in target_node and int(target_node.get("layer_controller_id")) > 0) else (int(target_node.get_meta("owner_id")) if target_node.has_meta("owner_id") else 1)
	if "you control" in req and t_owner != caster_id:
		return false
	if ("opponent controls" in req or "you don't control" in req) and t_owner == caster_id:
		return false

	var face_idx: int = int(target_node.get("active_face_index")) if "active_face_index" in target_node else 0
	var type_line := get_effective_type_line(target_node.card_data, face_idx, target_node).to_lower()
	var tgt_is_changeling := has_changeling(target_node.card_data, face_idx, target_node) and is_creature(target_node.card_data, face_idx, target_node)
	var type_tokens: Array[String] = []
	for tw in type_line.replace("—", " ").replace("-", " ").split(" ", false):
		var ctw := tw.strip_edges()
		if not ctw.is_empty(): type_tokens.append(ctw)

	if "nonland permanent" in req and ("land" in type_tokens):
		return false
	if "noncreature" in req and ("creature" in type_tokens):
		return false
	if "any target" in req:
		return ("creature" in type_tokens) or ("planeswalker" in type_tokens)
	var req_types_or: Array[String] = []
	for t_chk in ["creature", "artifact", "enchantment", "planeswalker", "battle"]:
		if t_chk in req and not ("non" + t_chk in req):
			req_types_or.append(t_chk)
	if "land" in req and not ("nonland" in req):
		req_types_or.append("land")
	if " or " in req and req_types_or.size() >= 2:
		var any_t_ok := false
		for ot in req_types_or:
			if ot in type_tokens:
				any_t_ok = true
				break
		if not any_t_ok:
			return false
	else:
		for rt in req_types_or:
			if not (rt in type_tokens):
				return false
	if "legendary" in req and not ("legendary" in type_line):
		return false
	for sub_t in ["villain", "hero", "wizard", "goblin", "elf", "zombie", "dragon", "angel", "demon", "vampire", "soldier", "warrior", "rogue", "knight", "cleric", "shaman", "pirate", "merfolk", "sliver", "human", "spirit", "beast", "elemental", "construct", "thopter", "servo", "aura", "equipment", "vehicle", "mountain", "island", "plains", "swamp", "forest", "gate", "desert", "cave", "ally", "assassin", "dinosaur", "eldrazi", "faerie", "ninja", "samurai", "spider", "symbiote", "mutant", "artificer", "monk", "druid", "scout", "bird", "cat", "dog", "rat", "wolf", "treefolk", "giant", "dwarf", "gnome", "horror", "illusion", "insect", "ooze", "phoenix", "saproling", "snake", "sphinx", "squirrel", "wall", "wurm"]:
		if sub_t in req and not ("non" + sub_t in req) and not (sub_t in type_line) and not tgt_is_changeling:
			return false

	if "mana value " in req:
		var mv_rx := MagicRules.rx("mana value (\\d+) or (less|greater)")
		var mv_m := mv_rx.search(req)
		if mv_m:
			var mv_lim := mv_m.get_string(1).to_int()
			var cmc_v := int(float(target_node.card_data.get("cmc", 0.0)))
			if mv_m.get_string(2) == "less" and cmc_v > mv_lim: return false
			if mv_m.get_string(2) == "greater" and cmc_v < mv_lim: return false
	if "power " in req:
		var pw_rx := MagicRules.rx("power (\\d+) or (less|greater)")
		var pw_m := pw_rx.search(req)
		if pw_m:
			var pw_lim := pw_m.get_string(1).to_int()
			var pw_v: int = int(target_node.get("dynamic_power")) if ("dynamic_power" in target_node) else str(target_node.card_data.get("power", "0")).to_int()
			if pw_m.get_string(2) == "less" and pw_v > pw_lim: return false
			if pw_m.get_string(2) == "greater" and pw_v < pw_lim: return false
	if "toughness " in req:
		var tn_rx := MagicRules.rx("toughness (\\d+) or (less|greater)")
		var tn_m := tn_rx.search(req)
		if tn_m:
			var tn_lim := tn_m.get_string(1).to_int()
			var tn_v: int = int(target_node.get("dynamic_toughness")) if ("dynamic_toughness" in target_node) else str(target_node.card_data.get("toughness", "0")).to_int()
			if tn_m.get_string(2) == "less" and tn_v > tn_lim: return false
			if tn_m.get_string(2) == "greater" and tn_v < tn_lim: return false

	return true

static func matches_permanent_filter(target_node: Variant, requirement: String, caster_id: int, source_card: Node3D = null) -> bool:
	if not (target_node is Node3D) or not is_instance_valid(target_node):
		return false
	if not bool(target_node.get("is_on_battlefield")):
		return false
	var req := requirement.to_lower().strip_edges()
	if req.is_empty():
		return true
	var t_owner: int = int(target_node.get("layer_controller_id")) if ("layer_controller_id" in target_node and int(target_node.get("layer_controller_id")) > 0) else (int(target_node.get_meta("owner_id")) if target_node.has_meta("owner_id") else 1)
	if "you control" in req and t_owner != caster_id:
		return false
	if ("opponent controls" in req or "you don't control" in req) and t_owner == caster_id:
		return false
	var face_idx: int = int(target_node.get("active_face_index")) if "active_face_index" in target_node else 0
	var type_line := get_effective_type_line(target_node.card_data, face_idx, target_node).to_lower()
	var tgt_is_changeling := has_changeling(target_node.card_data, face_idx, target_node) and is_creature(target_node.card_data, face_idx, target_node)
	var type_tokens: Array[String] = []
	for tw in type_line.replace("—", " ").replace("-", " ").split(" ", false):
		var ctw := tw.strip_edges()
		if not ctw.is_empty(): type_tokens.append(ctw)
	if "nonland permanent" in req and ("land" in type_tokens):
		return false
	if "noncreature" in req and ("creature" in type_tokens):
		return false
	var req_types_or: Array[String] = []
	for t_chk in ["creature", "artifact", "enchantment", "planeswalker", "battle"]:
		if t_chk in req and not ("non" + t_chk in req):
			req_types_or.append(t_chk)
	if "land" in req and not ("nonland" in req):
		req_types_or.append("land")
	if " or " in req and req_types_or.size() >= 2:
		var any_t_ok := false
		for ot in req_types_or:
			if ot in type_tokens:
				any_t_ok = true; break
		if not any_t_ok: return false
	else:
		for rt in req_types_or:
			if not (rt in type_tokens): return false
	if "legendary" in req and not ("legendary" in type_line):
		return false
	if "power " in req:
		var pw_rx := MagicRules.rx("power (\\d+) or (less|greater)")
		var pw_m := pw_rx.search(req)
		if pw_m:
			var pw_lim := pw_m.get_string(1).to_int()
			var pw_v: int = int(target_node.get("dynamic_power")) if ("dynamic_power" in target_node) else str(target_node.card_data.get("power", "0")).to_int()
			if pw_m.get_string(2) == "less" and pw_v > pw_lim: return false
			if pw_m.get_string(2) == "greater" and pw_v < pw_lim: return false
	if "toughness " in req:
		var tn_rx := MagicRules.rx("toughness (\\d+) or (less|greater)")
		var tn_m := tn_rx.search(req)
		if tn_m:
			var tn_lim := tn_m.get_string(1).to_int()
			var tn_v: int = int(target_node.get("dynamic_toughness")) if ("dynamic_toughness" in target_node) else str(target_node.card_data.get("toughness", "0")).to_int()
			if tn_m.get_string(2) == "less" and tn_v > tn_lim: return false
			if tn_m.get_string(2) == "greater" and tn_v < tn_lim: return false
	if "mana value " in req:
		var mv_rx := MagicRules.rx("mana value (\\d+) or (less|greater)")
		var mv_m := mv_rx.search(req)
		if mv_m:
			var mv_lim := mv_m.get_string(1).to_int()
			var cmc_v := int(float(target_node.card_data.get("cmc", 0.0)))
			if mv_m.get_string(2) == "less" and cmc_v > mv_lim: return false
			if mv_m.get_string(2) == "greater" and cmc_v < mv_lim: return false
	return true

static func get_land_colors(card_data: Dictionary) -> Array[String]:
	var colors: Array[String] = []

	var produced = card_data.get("produced_mana")
	if produced is Array and not produced.is_empty():
		for c in produced:
			var upper := str(c).to_upper()
			if not upper in colors:
				colors.append(upper)
		return colors

	var text := get_card_combined_text(card_data).to_upper()
	for color_char in ["W", "U", "B", "R", "G", "C"]:
		if ("{" + color_char + "}") in text and not color_char in colors:
			colors.append(color_char)

	if not colors.is_empty():
		return colors

	var type_line := get_card_type_line(card_data).to_lower()
	var card_name: String = card_data.get("name", "").to_lower()

	if "mountain" in type_line or "mountain" in card_name: colors.append("R")
	if "swamp" in type_line or "swamp" in card_name: colors.append("B")
	if "island" in type_line or "island" in card_name: colors.append("U")
	if "plains" in type_line or "plains" in card_name: colors.append("W")
	if "forest" in type_line or "forest" in card_name: colors.append("G")

	if colors.is_empty():
		colors.append("C")

	return colors

static func has_protection_from(target_node: Node3D, source_card: Node3D) -> bool:
	if not target_node or not is_instance_valid(target_node) or not source_card or not is_instance_valid(source_card):
		return false
	var pa: Variant = target_node.get("parsed_abilities")
	if not (pa is Dictionary): return false
	var prot_list: Array = pa.get("protection_from", [])
	if prot_list.is_empty(): return false

	var src_tl := get_effective_type_line(source_card.card_data, 0, source_card).to_lower()
	var src_color_words := get_effective_color_words(source_card.card_data, 0, source_card)

	for prot in prot_list:
		var p := str(prot).to_lower()
		if p == "everything": return true
		if p in src_color_words: return true
		if p.trim_suffix("s") in src_tl: return true
	return false


static func player_has_hexproof(pid: int, engine: Node) -> bool:
	if not engine or not ("battlefield_non_lands" in engine): return false
	for p in engine.battlefield_lands + engine.battlefield_non_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		if p.has_meta("phased_out") and bool(p.get_meta("phased_out")): continue
		if engine.get_card_controller_id(p) != pid: continue
		var ol := OracleParser.get_active_oracle_text_for_permanent(p).to_lower()
		for ln in ol.split("\n"):
			if "you have hexproof" in ln:
				if "as long as" in ln and "is untapped" in ln and bool(p.is_tapped):
					continue
				if "as long as" in ln and "is tapped" in ln and not bool(p.is_tapped):
					continue
				return true
	return false

static func player_has_shroud(pid: int, engine: Node) -> bool:
	if not engine or not ("battlefield_non_lands" in engine): return false
	for p in engine.battlefield_lands + engine.battlefield_non_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		if p.has_meta("phased_out") and bool(p.get_meta("phased_out")): continue
		if engine.get_card_controller_id(p) != pid: continue
		var ol := OracleParser.get_active_oracle_text_for_permanent(p).to_lower()
		for ln in ol.split("\n"):
			if "you have shroud" in ln:
				if "as long as" in ln and "is untapped" in ln and bool(p.is_tapped):
					continue
				if "as long as" in ln and "is tapped" in ln and not bool(p.is_tapped):
					continue
				return true
	return false

static func has_hexproof_from(target_node: Node3D, source_card: Node3D) -> bool:
	if not target_node or not is_instance_valid(target_node) or not source_card or not is_instance_valid(source_card):
		return false
	var pa: Variant = target_node.get("parsed_abilities")
	if not (pa is Dictionary): return false
	var hf_list: Array = pa.get("hexproof_from", [])
	if hf_list.is_empty(): return false
	var src_tl := get_card_type_line(source_card.card_data).to_lower()
	var src_colors: Array = source_card.card_data.get("colors", [])
	var color_names := {"W": "white", "U": "blue", "B": "black", "R": "red", "G": "green"}
	var src_color_words: Array[String] = []
	for c in src_colors:
		if color_names.has(str(c)): src_color_words.append(color_names[str(c)])
	for hf in hf_list:
		var h := str(hf).to_lower()
		if h in src_color_words: return true
		if h.trim_suffix("s") in src_tl: return true
	return false

static func is_damage_unpreventable(source_card: Node3D, engine: Node = null) -> bool:
	if source_card and is_instance_valid(source_card):
		var ot := str(get_card_attribute(source_card.card_data, "oracle_text", "")).to_lower()
		if "damage can't be prevented" in ot: return true
	if engine:
		for p in engine.battlefield_lands + engine.battlefield_non_lands:
			if not is_instance_valid(p): continue
			var pot := str(get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
			if "damage can't be prevented" in pot: return true
	return false

static func is_spell_uncounterable(spell_node: Node3D, engine: Node = null) -> bool:
	if not spell_node or not is_instance_valid(spell_node): return false
	var ot := str(get_card_attribute(spell_node.card_data, "oracle_text", "")).to_lower()
	if "this spell can't be countered" in ot or "can't be countered" in ot:
		return true
	if engine:
		var caster_id: int = engine.get_card_owner_id(spell_node)
		var tl := get_card_type_line(spell_node.card_data).to_lower()
		for p in engine.battlefield_lands + engine.battlefield_non_lands:
			if not is_instance_valid(p) or engine.get_card_owner_id(p) != caster_id: continue
			var pot := str(get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
			if "spells you control can't be countered" in pot: return true
			if "creature spells you control can't be countered" in pot and "creature" in tl: return true
	return false

static func matches_event_type_filter(event_raw: String, source_card: Node3D) -> bool:
	if not is_instance_valid(source_card):
		return false
	var f_i: int = int(source_card.get("active_face_index")) if "active_face_index" in source_card else 0
	var src_type := get_card_type_line(source_card.card_data, f_i).to_lower()
	if "type_overrides" in source_card:
		for ov in source_card.type_overrides:
			src_type += " " + str(ov).to_lower()
	if "nontoken" in event_raw and bool(source_card.get("is_token")):
		return false
	if "noncreature" in event_raw and ("creature" in src_type):
		return false
	if "nonland" in event_raw and ("land" in src_type):
		return false
	if "creature" in event_raw and not ("noncreature" in event_raw) and not ("creature" in src_type):
		return false
	if "land" in event_raw and not ("nonland" in event_raw) and not ("land" in src_type):
		return false
	if "artifact" in event_raw and not ("nonartifact" in event_raw) and not ("artifact" in src_type):
		return false
	if "enchantment" in event_raw and not ("nonenchantment" in event_raw) and not ("enchantment" in src_type):
		return false
	if "planeswalker" in event_raw and not ("planeswalker" in src_type):
		return false
	if "legendary" in event_raw and not ("legendary" in src_type):
		return false
	var src_is_changeling := has_changeling(source_card.card_data, f_i, source_card) and is_creature(source_card.card_data, f_i, source_card)
	var tok_rx := rx("[a-z0-9]+")
	var ev_tokens: Array[String] = []
	var ev_word_set := {}
	for tm in tok_rx.search_all(event_raw):
		var w := tm.get_string().to_lower()
		ev_tokens.append(w)
		ev_word_set[w] = true
	var src_word_set := {}
	for sm in tok_rx.search_all(src_type):
		src_word_set[sm.get_string().to_lower()] = true
	const _NON_CREATURE_SUBTYPES := ["aura", "equipment", "vehicle", "gate", "desert", "cave", "shrine", "saga", "food", "treasure", "clue", "blood", "map", "junk", "plains", "island", "swamp", "mountain", "forest"]
	const _EVENT_SUBTYPES := [
		"cat", "dog", "bird", "rat", "wolf", "bear", "fox", "rabbit", "mouse", "otter", "badger", "bat", "boar",
		"crab", "crocodile", "deer", "elk", "fish", "frog", "goat", "horse", "hound", "jackal", "lizard", "monkey",
		"ape", "ox", "pegasus", "unicorn", "whale", "spider", "scorpion", "snake", "worm", "wurm", "hydra", "kraken",
		"leviathan", "octopus", "serpent", "sphinx", "phoenix", "griffin", "drake", "angel", "demon", "devil", "imp",
		"dragon", "eldrazi", "sliver", "ally", "goblin", "elf", "zombie", "vampire", "skeleton", "spirit", "wraith",
		"specter", "horror", "nightmare", "shade", "human", "soldier", "knight", "warrior", "wizard", "cleric", "rogue",
		"shaman", "druid", "monk", "ninja", "samurai", "pirate", "assassin", "berserker", "archer", "scout", "artificer",
		"advisor", "noble", "peasant", "citizen", "detective", "warlock", "ranger", "bard", "merfolk", "faerie",
		"kithkin", "giant", "dwarf", "gnome", "halfling", "orc", "troll", "ogre", "minotaur", "centaur", "satyr",
		"nymph", "god", "demigod", "avatar", "elemental", "construct", "golem", "myr", "thopter", "servo",
		"scarecrow", "ooze", "fungus", "saproling", "plant", "treefolk", "insect", "beast", "dinosaur", "wall",
		"villain", "hero", "mutant", "symbiote", "aura", "equipment", "vehicle", "gate", "desert", "cave", "shrine",
		"saga", "food", "treasure", "clue", "blood", "map", "junk", "plains", "island", "swamp", "mountain", "forest"
	]
	var _sub_set := {}
	for st in _EVENT_SUBTYPES:
		_sub_set[st] = true
	var _or_handled := {}
	for ti in range(ev_tokens.size() - 2):
		if ev_tokens[ti + 1] == "or":
			var a_tok := ev_tokens[ti].trim_suffix("s") if (not _sub_set.has(ev_tokens[ti]) and ev_tokens[ti].ends_with("s")) else ev_tokens[ti]
			var b_tok := ev_tokens[ti + 2].trim_suffix("s") if (not _sub_set.has(ev_tokens[ti + 2]) and ev_tokens[ti + 2].ends_with("s")) else ev_tokens[ti + 2]
			if _sub_set.has(a_tok) and _sub_set.has(b_tok):
				_or_handled[a_tok] = true
				_or_handled[b_tok] = true
				var a_ok := src_word_set.has(a_tok) or (src_is_changeling and not (a_tok in _NON_CREATURE_SUBTYPES))
				var b_ok := src_word_set.has(b_tok) or (src_is_changeling and not (b_tok in _NON_CREATURE_SUBTYPES))
				if not (a_ok or b_ok):
					return false
	for sub_t in _EVENT_SUBTYPES:
		if _or_handled.has(sub_t):
			continue
		var has_sub_in_ev := ev_word_set.has(sub_t) or ev_word_set.has(sub_t + "s")
		if has_sub_in_ev and not ev_word_set.has("non" + sub_t) and not (("non-" + sub_t) in event_raw) and not src_word_set.has(sub_t):
			if src_is_changeling and not (sub_t in _NON_CREATURE_SUBTYPES):
				continue
			return false
	for kw in ["flying", "first strike", "double strike", "deathtouch", "trample", "vigilance", "lifelink", "haste", "reach", "indestructible", "hexproof", "shroud", "menace", "flash", "defender"]:
		if ("without " + kw) in event_raw:
			if source_card.has_method("has_keyword") and bool(source_card.has_keyword(kw)):
				return false
		elif ("with " + kw) in event_raw:
			if not (source_card.has_method("has_keyword") and bool(source_card.has_keyword(kw))):
				return false
	return true

static func matches_cast_spell_filter(event_raw: String, source_card: Node3D, perm: Node3D = null) -> bool:
	if not is_instance_valid(source_card):
		return false
	if ("this spell" in event_raw or "~" in event_raw) and perm != null and perm != source_card:
		return false
	var f_i: int = int(source_card.get("active_face_index")) if "active_face_index" in source_card else 0
	var src_type := get_card_type_line(source_card.card_data, f_i).to_lower()
	if "type_overrides" in source_card:
		for ov in source_card.type_overrides:
			src_type += " " + str(ov).to_lower()

	# Color filters (Angel's Feather, Kraken's Eye, multicolored, colorless, non-color, chosen color)
	var src_colors := get_effective_color_words(source_card.card_data, f_i, source_card)
	if "multicolored" in event_raw and src_colors.size() < 2:
		return false
	if "monocolored" in event_raw and src_colors.size() != 1:
		return false
	if "colorless" in event_raw and not src_colors.is_empty():
		return false
	var tok_rx := rx("[a-z0-9]+")
	var ev_word_set := {}
	for tm in tok_rx.search_all(event_raw):
		ev_word_set[tm.get_string().to_lower()] = true
	var color_words := ["white", "blue", "black", "red", "green"]
	for cw in color_words:
		if (ev_word_set.has("non" + cw) or ("non-" + cw) in event_raw) and (cw in src_colors):
			return false
	var mentioned_colors: Array[String] = []
	for cw in color_words:
		if ev_word_set.has(cw):
			mentioned_colors.append(cw)
	if not mentioned_colors.is_empty():
		if " or " in event_raw and mentioned_colors.size() >= 2:
			var any_c := false
			for cw in mentioned_colors:
				if cw in src_colors:
					any_c = true
					break
			if not any_c:
				return false
		else:
			for cw in mentioned_colors:
				if not (cw in src_colors):
					return false
	if "chosen color" in event_raw and perm != null and is_instance_valid(perm) and perm.has_meta("chosen_color"):
		var cc_sym := str(perm.get_meta("chosen_color")).to_upper()
		var cc_map := {"W": "white", "U": "blue", "B": "black", "R": "red", "G": "green"}
		var cc_word := str(cc_map.get(cc_sym, ""))
		if not cc_word.is_empty() and not (cc_word in src_colors):
			return false

	# Card types, supertypes, and subtypes
	if "instant or sorcery" in event_raw and not ("instant" in src_type or "sorcery" in src_type):
		return false
	if "instant spell" in event_raw and not ("instant or sorcery" in event_raw) and not ("instant" in src_type):
		return false
	if "sorcery spell" in event_raw and not ("instant or sorcery" in event_raw) and not ("sorcery" in src_type):
		return false
	if "historic" in event_raw and not ("legendary" in src_type or "artifact" in src_type or "saga" in src_type):
		return false
	if ("your commander" in event_raw or "a commander spell" in event_raw) and not (source_card.has_meta("is_commander") and bool(source_card.get_meta("is_commander"))):
		return false
	if not matches_event_type_filter(event_raw, source_card):
		return false

	# Mana value / CMC filters
	var cmc: int = int(round(float(source_card.card_data.get("cmc", 0.0))))
	var mv_ge := rx("(?:mana value|converted mana cost)\\s+(\\d+)\\s+or\\s+greater").search(event_raw)
	if mv_ge and cmc < mv_ge.get_string(1).to_int():
		return false
	var mv_le := rx("(?:mana value|converted mana cost)\\s+(\\d+)\\s+or\\s+less").search(event_raw)
	if mv_le and cmc > mv_le.get_string(1).to_int():
		return false

	# Cast origin zone filters
	var origin_z: String = str(source_card.get_meta("_last_cast_origin_zone")) if source_card.has_meta("_last_cast_origin_zone") else ("hand" if bool(source_card.get_meta("cast_from_hand", false)) else "")
	if "from anywhere other than your hand" in event_raw or "not from your hand" in event_raw:
		if origin_z == "hand" or origin_z.is_empty():
			return false
	elif "from your hand" in event_raw:
		if origin_z != "hand":
			return false
	if ("from your graveyard" in event_raw or "from a graveyard" in event_raw) and origin_z != "graveyard":
		return false
	if "from exile" in event_raw and origin_z != "exile":
		return false
	return true

static func can_activate_ability_restrictions(card_node: Node3D, ab: Dictionary, controller_id: int, engine: Node) -> Dictionary:
	if bool(ab.get("is_power_up", false)):
		if is_instance_valid(card_node) and card_node.has_meta("power_up_used"):
			return {"allowed": false, "reason": "Power-up: Already activated"}
	if bool(ab.get("is_exhaust", false)):
		var exh_k := "exhaust_used_" + sanitize_meta_key(str(ab.get("effect_raw", "")))
		if is_instance_valid(card_node) and card_node.has_meta(exh_k):
			return {"allowed": false, "reason": "Exhaust: Already activated"}
	if bool(ab.get("is_boast", false)):
		if not is_instance_valid(card_node) or not (card_node.has_meta("attacked_this_turn") and bool(card_node.get_meta("attacked_this_turn"))):
			return {"allowed": false, "reason": "Boast: Must have attacked this turn"}
		var t_num_b: int = int(engine.turn_manager.turn_number) if (engine and "turn_manager" in engine and engine.turn_manager) else 0
		if card_node.has_meta("boast_used_turn_" + str(t_num_b)):
			return {"allowed": false, "reason": "Boast: Once per turn"}
	if not is_instance_valid(card_node) or engine == null or engine.turn_manager == null:
		return {"allowed": false, "reason": "Unavailable"}
	var eff_l := str(ab.get("effect_raw", "")).to_lower()
	if ab.has("required_class_level"):
		var req_cl: int = int(ab.get("required_class_level", 1))
		var cur_cl: int = int(card_node.get("class_level")) if ("class_level" in card_node) else 1
		if bool(ab.get("is_class_level_up", false)):
			if cur_cl != req_cl:
				return {"allowed": false, "reason": ("Already Lv.%d+" % (req_cl + 1)) if cur_cl > req_cl else ("Need Lv.%d" % req_cl)}
		elif cur_cl < req_cl:
			return {"allowed": false, "reason": "Requires Lv.%d" % req_cl}
	var tm: Node = engine.turn_manager
	var is_sorc_ok: bool = tm.can_act_sorcery_speed(controller_id)
	if (bool(ab.get("sorcery_speed", false)) or bool(ab.get("sorcery_only", false)) or "activate only as a sorcery" in eff_l or "any time you could cast a sorcery" in eff_l) and not is_sorc_ok:
		return {"allowed": false, "reason": "Sorcery Speed"}
	if "activate only during your turn" in eff_l and tm.active_player_id != controller_id:
		return {"allowed": false, "reason": "Your Turn Only"}
	if "activate only during combat" in eff_l:
		var ph: int = int(tm.current_turn_phase)
		if not (ph in [2, 3, 4, 5, 6]): # COMBAT_BEGIN..COMBAT_END
			return {"allowed": false, "reason": "Combat Only"}
	if "activate only during your upkeep" in eff_l and (tm.active_player_id != controller_id or int(tm.current_turn_phase) != 1):
		return {"allowed": false, "reason": "Upkeep Only"}
	if "activate only if " in eff_l:
		if "is attacking" in eff_l and not bool(card_node.get("is_attacking")):
			return {"allowed": false, "reason": "Attacking Only"}
		if "is blocking" in eff_l and not bool(card_node.get("is_blocking")):
			return {"allowed": false, "reason": "Blocking Only"}
		if "is tapped" in eff_l and not bool(card_node.get("is_tapped")):
			return {"allowed": false, "reason": "Must Be Tapped"}
		if "is untapped" in eff_l and bool(card_node.get("is_tapped")):
			return {"allowed": false, "reason": "Must Be Untapped"}
		if "you control a commander" in eff_l and engine.has_method("has_controlled_commander") and not engine.has_controlled_commander(controller_id):
			return {"allowed": false, "reason": "Need Commander"}
	if "activate only once each turn" in eff_l or "activate only once per turn" in eff_l:
		var t_key := sanitize_meta_key("act_cnt_%d_%s" % [int(tm.turn_number), str(ab.get("cost_raw", ""))])
		if card_node.has_meta(t_key) and int(card_node.get_meta(t_key)) >= 1:
			return {"allowed": false, "reason": "Once Per Turn"}
	if "activate no more than twice each turn" in eff_l:
		var t_key2 := sanitize_meta_key("act_cnt_%d_%s" % [int(tm.turn_number), str(ab.get("cost_raw", ""))])
		if card_node.has_meta(t_key2) and int(card_node.get_meta(t_key2)) >= 2:
			return {"allowed": false, "reason": "Twice Per Turn"}
	return {"allowed": true, "reason": ""}

static func apply_label3d_shadow(lbl: Label3D, shadow_offset: Vector3 = Vector3(0.012, -0.014, -0.002), shadow_alpha: float = 0.80) -> Label3D:
	if lbl == null or not is_instance_valid(lbl):
		return null
	lbl.outline_size = 0
	var sh: Label3D = lbl.get_node_or_null("DropShadow") as Label3D
	if sh == null:
		sh = Label3D.new()
		sh.name = "DropShadow"
		lbl.add_child(sh)
	sh.font = lbl.font
	sh.font_size = lbl.font_size
	sh.pixel_size = lbl.pixel_size
	sh.billboard = lbl.billboard
	sh.no_depth_test = lbl.no_depth_test
	sh.double_sided = lbl.double_sided
	sh.horizontal_alignment = lbl.horizontal_alignment
	sh.vertical_alignment = lbl.vertical_alignment
	sh.outline_size = 0
	sh.render_priority = lbl.render_priority - 1
	sh.position = shadow_offset
	sh.modulate = Color(0.0, 0.0, 0.0, shadow_alpha * lbl.modulate.a)
	sh.text = lbl.text
	sh.visible = lbl.visible
	return sh

static func sync_label3d_shadow(lbl: Label3D, new_text: String = "__KEEP__") -> void:
	if lbl == null or not is_instance_valid(lbl):
		return
	if new_text != "__KEEP__":
		lbl.text = new_text
	var sh: Label3D = lbl.get_node_or_null("DropShadow") as Label3D
	if sh != null and is_instance_valid(sh):
		sh.text = lbl.text
		sh.visible = lbl.visible
		sh.font = lbl.font

static func validate_companion_restriction(companion_data: Dictionary, deck_cards: Array) -> Dictionary:
	var ol := str(get_card_attribute(companion_data, "oracle_text", "")).to_lower()
	var comp_line := ""
	for ln in ol.split("\n"):
		var l_s := ln.strip_edges()
		if l_s.begins_with("companion"):
			comp_line = l_s
			break
	if comp_line.is_empty():
		return {"valid": true, "reason": ""}
	if "even mana value" in comp_line:
		for c in deck_cards:
			if not (c is Dictionary): continue
			if is_land(c): continue
			var mv := int(round(float(c.get("cmc", 0.0))))
			if mv % 2 != 0:
				return {"valid": false, "reason": "Companion (Gyruda): %s has odd mana value %d" % [str(c.get("name", "Card")), mv]}
	elif "odd mana value" in comp_line:
		for c in deck_cards:
			if not (c is Dictionary): continue
			if is_land(c): continue
			var mv := int(round(float(c.get("cmc", 0.0))))
			if mv % 2 == 0:
				return {"valid": false, "reason": "Companion (Obosh): %s has even mana value %d" % [str(c.get("name", "Card")), mv]}
	elif "mana value 3 or greater" in comp_line:
		for c in deck_cards:
			if not (c is Dictionary): continue
			if is_land(c): continue
			var mv := int(round(float(c.get("cmc", 0.0))))
			if mv < 3:
				return {"valid": false, "reason": "Companion (Keruga): %s has mana value %d (< 3)" % [str(c.get("name", "Card")), mv]}
	elif "mana value 2 or less" in comp_line:
		for c in deck_cards:
			if not (c is Dictionary): continue
			var tl := get_card_type_line(c).to_lower()
			if "creature" in tl or "artifact" in tl or "enchantment" in tl or "planeswalker" in tl or "battle" in tl:
				var mv := int(round(float(c.get("cmc", 0.0))))
				if mv > 2:
					return {"valid": false, "reason": "Companion (Lurrus): %s has mana value %d (> 2)" % [str(c.get("name", "Card")), mv]}
	elif "cat, elemental, nightmare, dinosaur, or beast" in comp_line:
		for c in deck_cards:
			if not (c is Dictionary): continue
			var tl := get_card_type_line(c).to_lower()
			if "creature" in tl:
				if not ("cat" in tl or "elemental" in tl or "nightmare" in tl or "dinosaur" in tl or "beast" in tl or has_changeling(c)):
					return {"valid": false, "reason": "Companion (Kaheera): %s is not a Cat/Elemental/Nightmare/Dinosaur/Beast" % str(c.get("name", "Creature"))}
	elif "more than one of the same mana symbol" in comp_line:
		var sym_rx := rx("\\{([^}]+)\\}")
		for c in deck_cards:
			if not (c is Dictionary): continue
			var mc := str(get_card_attribute(c, "mana_cost", "")).to_upper()
			var seen := {}
			for m in sym_rx.search_all(mc):
				var s := m.get_string(1)
				if seen.has(s):
					return {"valid": false, "reason": "Companion (Jegantha): %s repeats {%s}" % [str(c.get("name", "Card")), s]}
				seen[s] = true
	elif "at least twenty cards more" in comp_line or "at least 20 cards more" in comp_line:
		return {"valid": false, "reason": "Companion (Yorion): Commander decks are fixed at 100 cards"}
	elif "activated ability" in comp_line:
		for c in deck_cards:
			if not (c is Dictionary): continue
			var tl := get_card_type_line(c).to_lower()
			if "creature" in tl or "artifact" in tl or "enchantment" in tl or "planeswalker" in tl or "battle" in tl:
				var c_ol := str(get_card_attribute(c, "oracle_text", ""))
				if not (":" in c_ol):
					return {"valid": false, "reason": "Companion (Zirda): %s lacks an activated ability" % str(c.get("name", "Card"))}
	elif "shares a card type" in comp_line:
		var shared := ["creature", "artifact", "enchantment", "planeswalker", "instant", "sorcery", "battle"]
		for c in deck_cards:
			if not (c is Dictionary): continue
			if is_land(c): continue
			var tl := get_card_type_line(c).to_lower()
			var kept: Array[String] = []
			for st in shared:
				if st in tl: kept.append(st)
			shared = kept
		if shared.is_empty():
			return {"valid": false, "reason": "Companion (Umori): nonland cards do not share a card type"}
	return {"valid": true, "reason": ""}
