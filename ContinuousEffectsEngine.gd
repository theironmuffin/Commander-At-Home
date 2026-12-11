class_name ContinuousEffectsEngine
extends RefCounted

const GRANTABLE_KEYWORDS: Array[String] = [
	"flying", "first strike", "double strike", "deathtouch", "trample",
	"vigilance", "lifelink", "haste", "reach", "indestructible", "hexproof",
	"shroud", "ward", "menace", "defender", "skulk", "fear", "intimidate",
	"shadow", "horsemanship"
]

const BASIC_LAND_TYPES: Array[String] = ["plains", "island", "swamp", "mountain", "forest"]
const MTG_COLORS: Array[String] = ["white", "blue", "black", "red", "green"]

static var _BASE_PT_REGEX: RegEx

static func _ensure_regex() -> void:
	if _BASE_PT_REGEX == null:
		_BASE_PT_REGEX = RegEx.new()
		_BASE_PT_REGEX.compile("(?:base power and toughness|becomes a)\\s+(\\d+)/(\\d+)")

static func _face_idx(card: Node3D) -> int:
	return int(card.active_face_index) if (card != null and is_instance_valid(card) and "active_face_index" in card) else 0

static func recalculate_layers(battlefield_lands: Array, battlefield_non_lands: Array, engine: Node = null) -> void:
	_ensure_regex()
	var all_permanents: Array = []
	all_permanents.append_array(battlefield_lands)
	all_permanents.append_array(battlefield_non_lands)
	for host_card in all_permanents.duplicate():
		if not is_instance_valid(host_card): continue
		var atts: Variant = host_card.get("attachments")
		if atts is Array:
			for att in atts:
				if is_instance_valid(att) and not (att in all_permanents):
					all_permanents.append(att)

	# Sort by CR 613 timestamp_seq so later continuous effects overwrite earlier ones
	all_permanents.sort_custom(func(a: Node3D, b: Node3D):
		var ta: int = int(a.get_meta("timestamp_seq")) if (is_instance_valid(a) and a.has_meta("timestamp_seq")) else 0
		var tb: int = int(b.get_meta("timestamp_seq")) if (is_instance_valid(b) and b.has_meta("timestamp_seq")) else 0
		return ta < tb
	)

	# Step 1: Reset layer modifiers on all permanents
	for card in all_permanents:
		if not is_instance_valid(card): continue
		if card.has_meta("granted_ward_cost"): card.remove_meta("granted_ward_cost")
		_reset_card_layers(card)

	# Layer 1: Copy Effects
	_apply_layer_1_copies(all_permanents)

	# Layer 2: Control-Changing Effects
	_apply_layer_2_control(all_permanents)

	# Layer 3: Text-Changing Effects
	_apply_layer_3_text(all_permanents)

	# Layer 4: Type-Changing Effects
	_apply_layer_4_types(all_permanents, engine)

	# Layer 5: Color-Changing Effects
	_apply_layer_5_colors(all_permanents)

	# Layer 6: Ability-Adding and Ability-Removing Effects
	_apply_layer_6_abilities(all_permanents, engine)
	_apply_layer_4_land_ability_overwrite(all_permanents)

	# Layer 7: Power / Toughness Modifications (7a -> 7b -> 7c -> 7d -> 7e)
	_apply_layer_7_power_toughness(all_permanents, battlefield_lands, battlefield_non_lands, engine)

	# Step 2: Sync visual badges and stats
	for card in all_permanents:
		if not is_instance_valid(card): continue
		if card.has_method("refresh_visual_status"):
			card.refresh_visual_status()

static func _reset_card_layers(card: Node3D) -> void:
	if "layer_controller_id" in card:
		card.layer_controller_id = -1
	if "type_overrides" in card:
		card.type_overrides.clear()
	if "type_removals" in card:
		card.type_removals.clear()
	if "type_replace" in card:
		card.type_replace = ""
	if "has_changeling" in card:
		card.has_changeling = false
	if "color_overrides" in card:
		card.color_overrides.clear()
	if "color_replace" in card:
		card.color_replace.clear()
	if "color_removals" in card:
		card.color_removals.clear()
	if "abilities_removed" in card:
		card.abilities_removed = false
	if "layer_granted_keywords" in card:
		card.layer_granted_keywords.clear()
	if "layer_granted_activated_abilities" in card:
		card.layer_granted_activated_abilities.clear()
	if "layer_base_power_override" in card:
		card.layer_base_power_override = -999
	if "layer_base_toughness_override" in card:
		card.layer_base_toughness_override = -999
	if "layer_power_modifier" in card:
		card.layer_power_modifier = 0
	if "layer_toughness_modifier" in card:
		card.layer_toughness_modifier = 0
	if "layer_pt_switched" in card:
		card.layer_pt_switched = false

static func _is_turn_condition_met(line_lower: String, controller: int, engine: Node) -> bool:
	if "during your turn" in line_lower or "as long as it's your turn" in line_lower or "if it's your turn" in line_lower or "on your turn" in line_lower:
		if engine == null or engine.turn_manager == null: return false
		return int(engine.turn_manager.active_player_id) == controller
	if "during each opponent's turn" in line_lower or "during an opponent's turn" in line_lower or "as long as it's not your turn" in line_lower:
		if engine == null or engine.turn_manager == null: return false
		return int(engine.turn_manager.active_player_id) != controller
	return true

static func _strip_turn_prefix(subj: String) -> String:
	var s := subj.strip_edges()
	for pref in ["during your turn, ", "as long as it's your turn, ", "if it's your turn, ", "on your turn, ", "during each opponent's turn, ", "during an opponent's turn, ", "as long as it's not your turn, "]:
		if s.begins_with(pref):
			s = s.substr(pref.length()).strip_edges()
	return s

static func _extract_as_long_as_condition(line: String) -> Array[String]:
	var s := line.strip_edges()
	var em_pos := s.find(" — ")
	if em_pos != -1 and em_pos < 28:
		s = s.substr(em_pos + 3).strip_edges()
	if s.begins_with("as long as "):
		var c_pos := s.find(",", 11)
		if c_pos > 11:
			return [s.substr(11, c_pos - 11).strip_edges(), s.substr(c_pos + 1).strip_edges()]
	var as_pos := s.find(" as long as ")
	if as_pos > 0:
		return [s.substr(as_pos + 12).strip_edges().trim_suffix("."), s.substr(0, as_pos).strip_edges().trim_suffix(",")]
	return ["", s]

static func _get_effective_controller(card: Node3D) -> int:
	if "layer_controller_id" in card and int(card.layer_controller_id) > 0:
		return int(card.layer_controller_id)
	if card.has_meta("control_override_player_id"):
		return int(card.get_meta("control_override_player_id"))
	return int(card.get_meta("owner_id")) if card.has_meta("owner_id") else 1

static func _apply_layer_1_copies(permanents: Array) -> void:
	for card in permanents:
		if not is_instance_valid(card): continue
		if card.has_meta("copy_of_card_data"):
			var copy_data: Variant = card.get_meta("copy_of_card_data")
			if copy_data is Dictionary and not copy_data.is_empty():
				if not card.has_meta("base_card_data_before_copy"):
					card.set_meta("base_card_data_before_copy", card.card_data.duplicate(true))
				for k in ["name", "type_line", "oracle_text", "power", "toughness", "colors", "cmc"]:
					if copy_data.has(k):
						card.card_data[k] = copy_data[k]
				if card.has_meta("copy_except_nonlegendary") and bool(card.get_meta("copy_except_nonlegendary")):
					var tl_c: String = str(card.card_data.get("type_line", ""))
					card.card_data["type_line"] = tl_c.replace("Legendary ", "").replace("legendary ", "")
				if card.has_meta("copy_except_name"):
					card.card_data["name"] = str(card.get_meta("copy_except_name"))
				if card.has_meta("copy_except_pt"):
					var ex_pt: Variant = card.get_meta("copy_except_pt")
					if ex_pt is Vector2i:
						card.card_data["power"] = str(ex_pt.x)
						card.card_data["toughness"] = str(ex_pt.y)
				if card.has_meta("copy_except_extra_types"):
					var extra_t: String = str(card.get_meta("copy_except_extra_types"))
					var cur_tl: String = str(card.card_data.get("type_line", ""))
					if not (extra_t.to_lower() in cur_tl.to_lower()):
						card.card_data["type_line"] = cur_tl + " " + extra_t
				if "parsed_abilities" in card:
					card.parsed_abilities = OracleParser.parse_oracle_text(str(card.card_data.get("oracle_text", "")))
					if card.has_meta("copy_except_extra_keywords"):
						var ex_kws: Variant = card.get_meta("copy_except_extra_keywords")
						if ex_kws is Array:
							var pa_kws: Array = card.parsed_abilities.get("keywords", [])
							for ekw in ex_kws:
								var ekw_l := str(ekw).to_lower()
								if not (ekw_l in pa_kws):
									pa_kws.append(ekw_l)
							card.parsed_abilities["keywords"] = pa_kws

static func _apply_layer_2_control(permanents: Array) -> void:
	var by_iid: Dictionary = {}
	for p_idx in permanents:
		if is_instance_valid(p_idx):
			by_iid[p_idx.get_instance_id()] = p_idx
	for source in permanents:
		if not is_instance_valid(source): continue
		if source.has_meta("control_bound_source_id"):
			var b_sid: int = int(source.get_meta("control_bound_source_id"))
			var b_ctrl: int = int(source.get_meta("control_bound_controller_id")) if source.has_meta("control_bound_controller_id") else -1
			var src_n: Node3D = by_iid.get(b_sid, null)
			var src_ok := src_n != null and is_instance_valid(src_n) and bool(src_n.is_on_battlefield) and not (src_n.has_meta("phased_out") and bool(src_n.get_meta("phased_out")))
			if src_ok and b_ctrl > 0:
				var cur_src_ctrl: int = int(src_n.get_meta("control_override_player_id")) if src_n.has_meta("control_override_player_id") else (int(src_n.get_meta("owner_id")) if src_n.has_meta("owner_id") else 1)
				if cur_src_ctrl != b_ctrl:
					src_ok = false
			if not src_ok:
				source.remove_meta("control_bound_source_id")
				source.remove_meta("control_bound_controller_id")
				source.remove_meta("control_override_player_id")
		if source.has_meta("control_override_player_id") and "layer_controller_id" in source:
			source.layer_controller_id = int(source.get_meta("control_override_player_id"))
		var oracle: String = OracleParser.get_active_oracle_text_for_permanent(source).to_lower()
		var controller: int = _get_effective_controller(source)
		var host: Node3D = source.get("attached_to")
		if host != null and is_instance_valid(host) and "layer_controller_id" in host:
			if "you control enchanted" in oracle or "control of enchanted" in oracle or "you control equipped" in oracle:
				host.layer_controller_id = controller

static func _apply_layer_3_text(permanents: Array) -> void:
	for source in permanents:
		if not is_instance_valid(source): continue
		if source.has_meta("text_replacements"):
			var rep: Variant = source.get_meta("text_replacements")
			if rep is Dictionary and source.card_data.has("oracle_text"):
				var txt: String = str(source.card_data["oracle_text"])
				for k in rep.keys():
					txt = txt.replace(str(k), str(rep[k]))
				source.card_data["oracle_text"] = txt

static func _apply_layer_4_types(permanents: Array, engine: Node = null) -> void:
	for source in permanents:
		if not is_instance_valid(source): continue
		if source.has_meta("animated_until_eot") or source.has_meta("animated_perm") or source.has_meta("crewed_until_eot"):
			if "type_overrides" in source and not ("Creature" in source.type_overrides):
				source.type_overrides.append("Creature")
		if source.has_method("has_custom_status") and source.has_custom_status("Ring-bearer"):
			if "type_overrides" in source and not ("Legendary" in source.type_overrides):
				source.type_overrides.append("Legendary")
		var oracle: String = OracleParser.get_active_oracle_text_for_permanent(source).to_lower()
		var ctrl_7b: int = _get_effective_controller(source)
		if "your turn" in oracle or "opponent's turn" in oracle:
			for line_7b in oracle.split("\n"):
				if not ("your turn" in line_7b or "opponent's turn" in line_7b): continue
				if not _is_turn_condition_met(line_7b, ctrl_7b, engine): continue
				var pt_7b_m := MagicRules.rx("is an? (\\d+)/(\\d+)").search(line_7b)
				if pt_7b_m:
					if "layer_base_power_override" in source: source.layer_base_power_override = pt_7b_m.get_string(1).to_int()
					if "layer_base_toughness_override" in source: source.layer_base_toughness_override = pt_7b_m.get_string(2).to_int()
		if engine != null and "devotion to " in oracle and "isn't a creature" in oracle and "type_removals" in source:
			for line_dev in oracle.split("\n"):
				if "devotion to " in line_dev and "isn't a creature" in line_dev:
					var dev_cols := MagicRules.parse_devotion_colors(line_dev)
					var thresh := 5
					var word_nums := {"one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10}
					var lt_m := MagicRules.rx("less than ([a-z0-9]+)").search(line_dev)
					if lt_m:
						var raw_t := lt_m.get_string(1)
						thresh = raw_t.to_int() if raw_t.is_valid_int() else int(word_nums.get(raw_t, 5))
					var cur_dev := MagicRules.get_devotion(_get_effective_controller(source), dev_cols, engine)
					if cur_dev < thresh and not ("Creature" in source.type_removals):
						source.type_removals.append("Creature")

		# Global additive land type shifts first (CR 613.8 dependency: Urborg before Blood Moon)
		if ("all lands are " in oracle or "nonbasic lands are " in oracle or "each land is a " in oracle) and ("in addition to its other" in oracle):
			var nonbasic_only := "nonbasic lands are " in oracle
			for lt in BASIC_LAND_TYPES:
				if ("are " + lt) in oracle or ("are " + lt + "s") in oracle or ("is a " + lt) in oracle:
					for target in permanents:
						if not is_instance_valid(target) or not MagicRules.is_land(target.card_data): continue
						if nonbasic_only and "basic" in MagicRules.get_card_type_line(target.card_data).to_lower(): continue
						if "type_overrides" in target:
							if target.has_meta("blood_moon_replaced"): target.remove_meta("blood_moon_replaced")
							if not (lt.capitalize() in target.type_overrides):
								target.type_overrides.append(lt.capitalize())
	# Replacing land type shifts second (e.g. Blood Moon overrides nonbasic lands)
	for source in permanents:
		if not is_instance_valid(source): continue
		var oracle_rep: String = OracleParser.get_active_oracle_text_for_permanent(source).to_lower()
		if ("all lands are " in oracle_rep or "nonbasic lands are " in oracle_rep or "each land is a " in oracle_rep) and not ("in addition to its other" in oracle_rep):
			var nonbasic_only_r := "nonbasic lands are " in oracle_rep
			for lt_r in BASIC_LAND_TYPES:
				if ("are " + lt_r) in oracle_rep or ("are " + lt_r + "s") in oracle_rep or ("is a " + lt_r) in oracle_rep:
					for target_r in permanents:
						if not is_instance_valid(target_r) or not MagicRules.is_land(target_r.card_data): continue
						if nonbasic_only_r and "basic" in MagicRules.get_card_type_line(target_r.card_data).to_lower(): continue
						if "type_overrides" in target_r:
							target_r.type_overrides.clear()
							target_r.set_meta("blood_moon_replaced", true)
							if not (lt_r.capitalize() in target_r.type_overrides):
								target_r.type_overrides.append(lt_r.capitalize())

		# Turn-based self-animation ("As long as it's your turn, ~ is a 4/4 Human Soldier creature...")
		var ctrl_l4: int = _get_effective_controller(source)
		if "type_overrides" in source and ("your turn" in oracle_rep or "opponent's turn" in oracle_rep):
			for line_t4 in oracle_rep.split("\n"):
				if not ("your turn" in line_t4 or "opponent's turn" in line_t4): continue
				if not _is_turn_condition_met(line_t4, ctrl_l4, engine): continue
				if (" is a " in line_t4 or " is an " in line_t4) and "creature" in line_t4:
					if not ("Creature" in source.type_overrides): source.type_overrides.append("Creature")
					for st_w in ["human", "soldier", "warrior", "knight", "angel", "dragon", "wizard", "cleric", "rogue", "elemental", "spirit", "artifact"]:
						if (" " + st_w + " ") in (" " + line_t4.replace(".", " ").replace(",", " ") + " "):
							if not (st_w.capitalize() in source.type_overrides):
								source.type_overrides.append(st_w.capitalize())

		# Preserve temporary/permanent animation types across layer reset
		if "type_overrides" in source and (source.has_meta("animated_until_eot") or source.has_meta("crewed_until_eot") or source.has_meta("earthbent")):
			if not ("Creature" in source.type_overrides):
				source.type_overrides.append("Creature")
		# Global type animation (Opalescence / March of the Machines) - Layer 4
		if "each other non-aura enchantment is a creature" in oracle_rep or "each noncreature artifact is an artifact creature" in oracle_rep:
			var is_ench_anim := "each other non-aura enchantment is a creature" in oracle_rep
			for t_anim in permanents:
				if not is_instance_valid(t_anim) or not ("type_overrides" in t_anim): continue
				var t_tl_a := MagicRules.get_card_type_line(t_anim.card_data, _face_idx(t_anim)).to_lower()
				if is_ench_anim:
					if t_anim != source and "enchantment" in t_tl_a and not ("aura" in t_tl_a):
						if not ("Creature" in t_anim.type_overrides): t_anim.type_overrides.append("Creature")
				else:
					if "artifact" in t_tl_a and not ("creature" in t_tl_a):
						if not ("Creature" in t_anim.type_overrides): t_anim.type_overrides.append("Creature")

		# Attachment type changes (e.g. "Enchanted creature is a green Elk creature", "is an Insect artifact creature")
		var host: Node3D = source.get("attached_to")
		if host != null and is_instance_valid(host) and "type_overrides" in host:
			if ("enchanted creature" in oracle_rep or "equipped creature" in oracle_rep or "enchanted permanent" in oracle_rep) and " is " in oracle_rep:
				for line_l4 in oracle_rep.split("\n"):
					if not ("enchanted " in line_l4 or "equipped " in line_l4): continue
					var is_pos := line_l4.find(" is ")
					if is_pos == -1: continue
					var tail_l4 := line_l4.substr(is_pos + 4)
					for t_word in ["artifact", "creature", "enchantment", "land", "elk", "treefolk", "frog", "insect", "beast", "bird", "fish", "elephant", "monkey", "ape", "snake", "wolf", "bear", "dog", "cat", "coward", "dragon", "angel", "zombie", "elf", "goblin", "treasure"]:
						if (" " + t_word + " ") in (" " + tail_l4.replace(".", " ").replace(",", " ") + " "):
							if not (t_word.capitalize() in host.type_overrides):
								host.type_overrides.append(t_word.capitalize())

static func _apply_layer_5_colors(permanents: Array) -> void:
	for source in permanents:
		if not is_instance_valid(source): continue
		var oracle: String = OracleParser.get_active_oracle_text_for_permanent(source).to_lower()

		if "are every creature type" in oracle or "is every creature type" in oracle:
			var ctrl_c := _get_effective_controller(source)
			for t_ch in permanents:
				if is_instance_valid(t_ch) and MagicRules.is_creature(t_ch.card_data, _face_idx(t_ch), t_ch) and _get_effective_controller(t_ch) == ctrl_c and "has_changeling" in t_ch:
					t_ch.has_changeling = true
		if "all creatures are " in oracle:
			var add_col := "in addition to" in oracle
			for col in MTG_COLORS:
				if ("are " + col) in oracle:
					for target in permanents:
						if not is_instance_valid(target) or not MagicRules.is_creature(target.card_data, _face_idx(target), target): continue
						if add_col and "color_overrides" in target and not (col in target.color_overrides):
							target.color_overrides.append(col)
						elif not add_col and "color_replace" in target:
							if not (col in target.color_replace): target.color_replace.append(col)

		var host: Node3D = source.get("attached_to")
		if host != null and is_instance_valid(host) and "color_overrides" in host:
			if ("enchanted creature" in oracle or "equipped creature" in oracle or "enchanted permanent" in oracle) and " is " in oracle:
				if "colorless" in oracle:
					host.color_overrides.clear()
				elif "all colors" in oracle:
					for col in MTG_COLORS:
						if not (col in host.color_overrides): host.color_overrides.append(col)
				else:
					for col in MTG_COLORS:
						if (("is " + col) in oracle or ("is a " + col) in oracle or ("is an " + col) in oracle) and not (col in host.color_overrides):
							host.color_overrides.append(col)

static func _apply_layer_6_abilities(permanents: Array, engine: Node = null) -> void:
	# Pass A: Ability Removal ("loses all abilities")
	for source in permanents:
		if not is_instance_valid(source): continue
		var oracle: String = OracleParser.get_active_oracle_text_for_permanent(source).to_lower()
		var host: Node3D = source.get("attached_to")
		var src_ts: int = int(source.get_meta("timestamp_id")) if source.has_meta("timestamp_id") else int(source.get_instance_id())
		if host != null and is_instance_valid(host) and "abilities_removed" in host:
			if "loses all abilities" in oracle or "lose all abilities" in oracle:
				host.abilities_removed = true
				host.set_meta("abilities_removed_ts", maxi(int(host.get_meta("abilities_removed_ts")) if host.has_meta("abilities_removed_ts") else 0, src_ts))
		if "all creatures lose all abilities" in oracle:
			for target in permanents:
				if is_instance_valid(target) and MagicRules.is_creature(target.card_data, _face_idx(target), target) and "abilities_removed" in target:
					target.abilities_removed = true
					target.set_meta("abilities_removed_ts", maxi(int(target.get_meta("abilities_removed_ts")) if target.has_meta("abilities_removed_ts") else 0, src_ts))

	# Pass B: Ability Additions (Equipment, Auras, Anthems, Temporary EOT Grants)
	for source in permanents:
		if not is_instance_valid(source): continue
		var oracle: String = OracleParser.get_active_oracle_text_for_permanent(source).to_lower()
		var controller: int = _get_effective_controller(source)

		# Permanent & temporary EOT keyword grants (from spells/abilities, e.g. Earthbend haste)
		for kw_meta in ["perm_granted_keywords", "temp_granted_keywords"]:
			if source.has_meta(kw_meta):
				var tmp_kws: Variant = source.get_meta(kw_meta)
				if tmp_kws is Array:
					for kw in tmp_kws:
						if source.has_method("grant_layer_keyword"):
							source.grant_layer_keyword(str(kw))

		# Equipment / Aura granting abilities to host
		var host: Node3D = source.get("attached_to")
		if host != null and is_instance_valid(host):
			var grant_src_ts: int = int(source.get_meta("timestamp_id")) if source.has_meta("timestamp_id") else int(source.get_instance_id())
			var rem_ts: int = int(host.get_meta("abilities_removed_ts")) if (host.get("abilities_removed") and host.has_meta("abilities_removed_ts")) else -1
			if rem_ts == -1 or grant_src_ts > rem_ts:
				if "equipped creature" in oracle or "enchanted creature" in oracle or "equipped permanent" in oracle or "enchanted permanent" in oracle:
					for kw in GRANTABLE_KEYWORDS:
						if kw in oracle and host.has_method("grant_layer_keyword"):
							host.grant_layer_keyword(kw)
				if "parsed_abilities" in source:
					for gaa in source.parsed_abilities.get("granted_attachment_abilities", []):
						var gw_att := str(gaa.get("ward_cost", ""))
						if not gw_att.is_empty():
							host.set_meta("granted_ward_cost", gw_att)

		# Level Up tiers (CR 702.87)
		if "parsed_abilities" in source and source.has_method("get_named_counter"):
			var lv_tiers: Array = source.parsed_abilities.get("level_tiers", [])
			if not lv_tiers.is_empty():
				var lv_cnt: int = source.get_named_counter("level")
				for lt in lv_tiers:
					if lv_cnt >= int(lt.get("min_lv", 0)) and lv_cnt <= int(lt.get("max_lv", 999)):
						var lp: int = int(lt.get("pow", -999))
						var lt_v: int = int(lt.get("tou", -999))
						if lp != -999 and "layer_base_power_override" in source: source.layer_base_power_override = lp
						if lt_v != -999 and "layer_base_toughness_override" in source: source.layer_base_toughness_override = lt_v
						var l_or := str(lt.get("oracle", "")).to_lower()
						for kw in GRANTABLE_KEYWORDS:
							if kw in l_or and source.has_method("grant_layer_keyword"):
								source.grant_layer_keyword(kw)
						break

		var src_oracle_low: String = str(OracleParser.get_active_oracle_text_for_permanent(source)).to_lower()
		# Infinity (CR 702.186): active while all lands you control are tapped
		if "parsed_abilities" in source and not (source.parsed_abilities.get("infinity_effects", []) as Array).is_empty():
			var all_tapped_inf := true
			for bl_i in permanents:
				if is_instance_valid(bl_i) and MagicRules.is_land(bl_i.card_data) and _get_effective_controller(bl_i) == controller and not bool(bl_i.is_tapped):
					all_tapped_inf = false; break
			if all_tapped_inf:
				for inf_e in source.parsed_abilities.get("infinity_effects", []):
					var inf_l := str(inf_e).to_lower()
					var inf_pt: Vector2i = OracleParser.parse_pt_modifier(inf_l)
					if inf_pt != Vector2i.ZERO:
						source.layer_power_modifier += inf_pt.x
						source.layer_toughness_modifier += inf_pt.y
					for kw in GRANTABLE_KEYWORDS:
						if kw in inf_l and source.has_method("grant_layer_keyword"):
							source.grant_layer_keyword(kw)

		# Mutate merged abilities (CR 702.140)
		if source.has_meta("mutated_oracle_texts"):
			for m_or_t in (source.get_meta("mutated_oracle_texts") as Array):
				var m_low := str(m_or_t).to_lower()
				for kw in GRANTABLE_KEYWORDS:
					if kw in m_low and source.has_method("grant_layer_keyword"):
						source.grant_layer_keyword(kw)

		# Hidden Agenda (CR 702.106)
		if source.has_meta("hidden_agenda_revealed") and bool(source.get_meta("hidden_agenda_revealed")) and source.has_meta("hidden_agenda_name"):
			var ha_name: String = str(source.get_meta("hidden_agenda_name")).to_lower()
			if not ha_name.is_empty():
				var ha_pt: Vector2i = OracleParser.parse_pt_modifier(src_oracle_low)
				for bp_ha in permanents:
					if not is_instance_valid(bp_ha) or not MagicRules.is_creature(bp_ha.card_data, _face_idx(bp_ha), bp_ha) or _get_effective_controller(bp_ha) != controller: continue
					if str(bp_ha.card_data.get("name", "")).to_lower() == ha_name:
						if ha_pt != Vector2i.ZERO:
							bp_ha.layer_power_modifier += ha_pt.x
							bp_ha.layer_toughness_modifier += ha_pt.y
						for kw in GRANTABLE_KEYWORDS:
							if kw in src_oracle_low and bp_ha.has_method("grant_layer_keyword"):
								bp_ha.grant_layer_keyword(kw)

		# Soulbond paired bonuses (CR 702.95)
		if source.has_meta("soulbond_partner"):
			var sb_p: Variant = source.get_meta("soulbond_partner")
			if not (sb_p is Node3D) or not is_instance_valid(sb_p) or not bool((sb_p as Node3D).get("is_on_battlefield")) or _get_effective_controller(sb_p as Node3D) != controller:
				source.remove_meta("soulbond_partner")
			else:
				var partner_n := sb_p as Node3D
				for sb_line in src_oracle_low.split("\n"):
					if "as long as" in sb_line and "paired with another creature" in sb_line:
						var pt_m_sb: Vector2i = OracleParser.parse_pt_modifier(sb_line)
						if pt_m_sb != Vector2i.ZERO:
							source.layer_power_modifier += pt_m_sb.x
							source.layer_toughness_modifier += pt_m_sb.y
							partner_n.layer_power_modifier += pt_m_sb.x
							partner_n.layer_toughness_modifier += pt_m_sb.y
						for kw in GRANTABLE_KEYWORDS:
							if kw in sb_line:
								if source.has_method("grant_layer_keyword"): source.grant_layer_keyword(kw)
								if partner_n.has_method("grant_layer_keyword"): partner_n.grant_layer_keyword(kw)

		# Background / Commander granted keywords & ward ("Commander creatures you own have ...")
		if "parsed_abilities" in source:
			for gca in source.parsed_abilities.get("granted_commander_abilities", []):
				for target in permanents:
					if not is_instance_valid(target): continue
					if target.has_meta("is_commander") and bool(target.get_meta("is_commander")) and MagicRules.is_creature(target.card_data, _face_idx(target), target) and _get_effective_controller(target) == controller:
						for g_kw in gca.get("keywords", []):
							if target.has_method("grant_layer_keyword"):
								target.grant_layer_keyword(str(g_kw))
						var gw_c := str(gca.get("ward_cost", ""))
						if not gw_c.is_empty():
							target.set_meta("granted_ward_cost", gw_c)

		# Generic & tribal anthems granting keywords AND quoted activated abilities ("Creatures you control have \"{T}: ...\"")
		var raw_oracle := OracleParser.get_active_oracle_text_for_permanent(source)
		var grant_src_ts_l6: int = int(source.get_meta("timestamp_id")) if source.has_meta("timestamp_id") else int(source.get_instance_id())
		for raw_line in raw_oracle.split("\n"):
			var line := raw_line.to_lower()
			if "abilities_removed" in source and bool(source.abilities_removed): continue
			if source.has_meta("phased_out") and bool(source.get_meta("phased_out")): continue
			if not _is_turn_condition_met(line, controller, engine): continue
			var cond_parts := _extract_as_long_as_condition(line)
			var as_cond: String = cond_parts[0]
			var body_line: String = cond_parts[1]
			if not as_cond.is_empty():
				if engine == null or not AbilityResolver.evaluate_condition(as_cond, source, engine, controller):
					continue
			if ("your turn" in line or "opponent's turn" in line or not as_cond.is_empty()) and (" is a " in body_line or " is an " in body_line) and " with " in body_line:
				var with_tail := body_line.substr(body_line.find(" with ") + 6)
				for kw_t in GRANTABLE_KEYWORDS:
					if kw_t in with_tail and source.has_method("grant_layer_keyword"):
						source.grant_layer_keyword(kw_t)
			if not (" have " in body_line or " has " in body_line): continue
			if "commander creatures you own" in body_line or "commanders you control" in body_line: continue
			var split_tok := " have " if " have " in body_line else " has "
			var split_pos := body_line.find(split_tok)
			var subj := _strip_turn_prefix(body_line.substr(0, split_pos).strip_edges())
			for g_sep in [" get ", " gets ", " gain ", " gains "]:
				if g_sep in subj:
					subj = subj.substr(0, subj.find(g_sep)).strip_edges()
					break
			var eff_part := body_line.substr(split_pos + split_tok.length())
			var raw_eff_part := raw_line
			var raw_low := raw_line.to_lower()
			var raw_body_off := raw_low.find(body_line)
			if raw_body_off != -1 and raw_body_off + split_pos + split_tok.length() <= raw_line.length():
				raw_eff_part = raw_line.substr(raw_body_off + split_pos + split_tok.length())
			var quoted_acts: Array = []
			var qp_i := 0
			while true:
				var qa := raw_eff_part.find('"', qp_i)
				if qa == -1: break
				var qb := raw_eff_part.find('"', qa + 1)
				if qb == -1: break
				var q_sub := raw_eff_part.substr(qa + 1, qb - qa - 1).strip_edges()
				if not q_sub.is_empty():
					var q_parsed := OracleParser.parse_oracle_text(q_sub)
					for q_ab in q_parsed.get("activated_abilities", []):
						quoted_acts.append(q_ab)
				qp_i = qb + 1
			var is_attach_subj := ("enchanted " in subj or "equipped " in subj)
			for target in permanents:
				if not is_instance_valid(target): continue
				var matched_t: bool = (target == host) if is_attach_subj else _matches_anthem_subject(subj, target, source, controller)
				if not matched_t: continue
				var rem_ts_t: int = int(target.get_meta("abilities_removed_ts")) if (target.get("abilities_removed") and target.has_meta("abilities_removed_ts")) else -1
				if rem_ts_t != -1 and grant_src_ts_l6 <= rem_ts_t: continue
				if not is_attach_subj:
					for kw in GRANTABLE_KEYWORDS:
						if kw in eff_part and target.has_method("grant_layer_keyword"):
							target.grant_layer_keyword(kw)
				if "layer_granted_activated_abilities" in target:
					for q_ab in quoted_acts:
						target.layer_granted_activated_abilities.append(q_ab)

static func _apply_layer_7_power_toughness(permanents: Array, battlefield_lands: Array, battlefield_non_lands: Array, engine: Node = null) -> void:
	# Layer 7a: Characteristic-Defining Abilities (*/*)
	for source in permanents:
		if not is_instance_valid(source) or not MagicRules.is_creature(source.card_data, _face_idx(source), source): continue
		var oracle: String = OracleParser.get_active_oracle_text_for_permanent(source).to_lower()
		var controller: int = _get_effective_controller(source)
		if "power and toughness are each equal to " in oracle:
			var val: int = _count_matching_objects(oracle, controller, battlefield_lands, battlefield_non_lands, engine)
			if "layer_base_power_override" in source: source.layer_base_power_override = val
			if "layer_base_toughness_override" in source: source.layer_base_toughness_override = val
		else:
			if "power is equal to " in oracle and "layer_base_power_override" in source:
				source.layer_base_power_override = _count_matching_objects(oracle, controller, battlefield_lands, battlefield_non_lands, engine)
			if "toughness is equal to " in oracle and "layer_base_toughness_override" in source:
				source.layer_base_toughness_override = _count_matching_objects(oracle, controller, battlefield_lands, battlefield_non_lands, engine)

	# Layer 7b: Set Base Power / Toughness ("has base power and toughness X/Y", "becomes a X/Y")
	for source in permanents:
		if not is_instance_valid(source): continue
		if source.has_meta("base_pt_override"):
			var bpt: Variant = source.get_meta("base_pt_override")
			if bpt is Vector2i:
				if "layer_base_power_override" in source: source.layer_base_power_override = bpt.x
				if "layer_base_toughness_override" in source: source.layer_base_toughness_override = bpt.y

		var oracle: String = OracleParser.get_active_oracle_text_for_permanent(source).to_lower()
		var bm := _BASE_PT_REGEX.search(oracle)
		if bm:
			var bp := bm.get_string(1).to_int()
			var bt := bm.get_string(2).to_int()
			var host: Node3D = source.get("attached_to")
			if host != null and is_instance_valid(host) and MagicRules.is_creature(host.card_data, _face_idx(host), host):
				if "enchanted creature" in oracle or "equipped creature" in oracle:
					if "layer_base_power_override" in host: host.layer_base_power_override = bp
					if "layer_base_toughness_override" in host: host.layer_base_toughness_override = bt
			elif "all creatures" in oracle:
				for target in battlefield_non_lands:
					if is_instance_valid(target) and MagicRules.is_creature(target.card_data, _face_idx(target), target):
						if "layer_base_power_override" in target: target.layer_base_power_override = bp
						if "layer_base_toughness_override" in target: target.layer_base_toughness_override = bt

	# Layer 7b: Opalescence / March of the Machines P/T = CMC (timestamp-ordered with Humility 1/1)
	for source in permanents:
		if not is_instance_valid(source): continue
		var ol_7b_a := OracleParser.get_active_oracle_text_for_permanent(source).to_lower()
		if "power and toughness each equal to its mana value" in ol_7b_a and ("each other non-aura enchantment" in ol_7b_a or "each noncreature artifact" in ol_7b_a):
			var is_ench_a := "each other non-aura enchantment" in ol_7b_a
			for t_a in permanents:
				if not is_instance_valid(t_a): continue
				var t_tl_7b := MagicRules.get_card_type_line(t_a.card_data, _face_idx(t_a)).to_lower()
				var match_a: bool = (t_a != source and "enchantment" in t_tl_7b and not ("aura" in t_tl_7b)) if is_ench_a else ("artifact" in t_tl_7b and not ("creature" in t_tl_7b))
				if match_a:
					var mv_a: int = int(float(t_a.card_data.get("cmc", 0.0)))
					if "layer_base_power_override" in t_a: t_a.layer_base_power_override = mv_a
					if "layer_base_toughness_override" in t_a: t_a.layer_base_toughness_override = mv_a

	# Layer 7b (Commander / Background base P/T grants, e.g. Raised by Giants)
	for source in permanents:
		if not is_instance_valid(source) or not ("parsed_abilities" in source): continue
		var src_ctrl: int = _get_effective_controller(source)
		for gca in source.parsed_abilities.get("granted_commander_abilities", []):
			var bpt_g: Variant = gca.get("base_pt", Vector2i(-1, -1))
			if bpt_g is Vector2i and (bpt_g as Vector2i).x >= 0:
				for target in battlefield_non_lands:
					if not is_instance_valid(target): continue
					if target.has_meta("is_commander") and bool(target.get_meta("is_commander")) and MagicRules.is_creature(target.card_data, _face_idx(target), target) and _get_effective_controller(target) == src_ctrl:
						if "layer_base_power_override" in target: target.layer_base_power_override = (bpt_g as Vector2i).x
						if "layer_base_toughness_override" in target: target.layer_base_toughness_override = (bpt_g as Vector2i).y

	# Layer 7c: Modify P/T without setting (Anthems + Equipment/Auras)
	for source in permanents:
		if not is_instance_valid(source): continue
		var oracle: String = OracleParser.get_active_oracle_text_for_permanent(source).to_lower()
		var controller: int = _get_effective_controller(source)

		# Background / Commander granted P/T buffs
		if "parsed_abilities" in source:
			for gca in source.parsed_abilities.get("granted_commander_abilities", []):
				var g_pt: Variant = gca.get("pt_boost", Vector2i.ZERO)
				if g_pt is Vector2i and g_pt != Vector2i.ZERO:
					for target in battlefield_non_lands:
						if not is_instance_valid(target): continue
						if target.has_meta("is_commander") and bool(target.get_meta("is_commander")) and MagicRules.is_creature(target.card_data, _face_idx(target), target) and _get_effective_controller(target) == controller:
							target.layer_power_modifier += (g_pt as Vector2i).x
							target.layer_toughness_modifier += (g_pt as Vector2i).y

		if "abilities_removed" in source and bool(source.abilities_removed): continue
		if source.has_meta("phased_out") and bool(source.get_meta("phased_out")): continue
		# Generic & tribal P/T anthems ("Other Squirrels get +1/+1", "Creatures your opponents control get -1/-1", etc.)
		for line in oracle.split("\n"):
			if "until end of turn" in line: continue
			if "enchanted " in line or "equipped " in line: continue
			if not _is_turn_condition_met(line, controller, engine): continue
			var cond_parts_7c := _extract_as_long_as_condition(line)
			var as_cond_7c: String = cond_parts_7c[0]
			var body_7c: String = cond_parts_7c[1]
			if not as_cond_7c.is_empty():
				if engine == null or not AbilityResolver.evaluate_condition(as_cond_7c, source, engine, controller):
					continue
			if not (" get " in body_7c or " gets " in body_7c): continue
			var split_tok := " get " if " get " in body_7c else " gets "
			var subj := _strip_turn_prefix(body_7c.split(split_tok)[0].strip_edges())
			var mod := OracleParser.parse_pt_modifier(body_7c)
			if mod != Vector2i.ZERO:
				var ant_mult: int = 1
				if "for each " in body_7c:
					ant_mult = _count_matching_objects(body_7c, controller, battlefield_lands, battlefield_non_lands, engine)
				if ant_mult != 0:
					for target in permanents:
						if not is_instance_valid(target): continue
						if _matches_anthem_subject(subj, target, source, controller):
							target.layer_power_modifier += mod.x * ant_mult
							target.layer_toughness_modifier += mod.y * ant_mult

		# Attachments (Auras & Equipment): apply every P/T modifier line referencing enchanted/equipped host
		var host: Node3D = source.get("attached_to")
		if host != null and is_instance_valid(host) and MagicRules.is_creature(host.card_data, _face_idx(host), host):
			for line in oracle.split("\n"):
				if "equipped creature" in line or "enchanted creature" in line or "equipped permanent" in line or "enchanted permanent" in line or ("it gets " in line and ("enchanted " in oracle or "equipped " in oracle)):
					var mod := OracleParser.parse_pt_modifier(line)
					if mod != Vector2i.ZERO:
						var mult: int = 1
						if "for each " in line:
							mult = _count_matching_objects(line, controller, battlefield_lands, battlefield_non_lands, engine)
						host.layer_power_modifier += mod.x * mult
						host.layer_toughness_modifier += mod.y * mult

	# Layer 7d (+1/+1 and -1/-1 counters) is folded into Card3D.reset_dynamic_stats().

	# Layer 7e: Switch Power and Toughness
	for source in permanents:
		if not is_instance_valid(source): continue
		if source.has_meta("pt_switched") and bool(source.get_meta("pt_switched")) and "layer_pt_switched" in source:
			source.layer_pt_switched = true

static func _apply_layer_4_land_ability_overwrite(permanents: Array) -> void:
	for p in permanents:
		if is_instance_valid(p) and p.has_meta("blood_moon_replaced") and bool(p.get_meta("blood_moon_replaced")):
			if "abilities_removed" in p: p.abilities_removed = true

static func _count_matching_objects(oracle: String, controller: int, battlefield_lands: Array, battlefield_non_lands: Array, engine: Node = null) -> int:
	var count := 0
	if "card in your hand" in oracle or "cards in your hand" in oracle:
		if engine != null:
			var h_arr: Array = engine.hand_cards if controller == engine.local_player_id else engine.player_hands.get(controller, [])
			return h_arr.size()
	if "creatures you control" in oracle:
		for c in battlefield_non_lands:
			if is_instance_valid(c) and MagicRules.is_creature(c.card_data, _face_idx(c), c) and _get_effective_controller(c) == controller:
				count += 1
	elif "lands you control" in oracle:
		for l in battlefield_lands:
			if is_instance_valid(l) and _get_effective_controller(l) == controller:
				count += 1
	elif "artifacts you control" in oracle:
		for c in battlefield_non_lands:
			if is_instance_valid(c) and "artifact" in MagicRules.get_card_type_line(c.card_data).to_lower() and _get_effective_controller(c) == controller:
				count += 1
	elif "enchantments you control" in oracle:
		for c in battlefield_non_lands:
			if is_instance_valid(c) and "enchantment" in MagicRules.get_card_type_line(c.card_data).to_lower() and _get_effective_controller(c) == controller:
				count += 1
	else:
		var fe_rx := MagicRules.rx("for each ([a-z\\-]+) you control")
		var fe_m := fe_rx.search(oracle)
		if fe_m:
			var want_t := fe_m.get_string(1).strip_edges().to_lower()
			var sing_t := want_t.trim_suffix("s") if want_t.ends_with("s") and want_t.length() > 3 else want_t
			for p in battlefield_lands + battlefield_non_lands:
				if not is_instance_valid(p) or _get_effective_controller(p) != controller: continue
				var tl := MagicRules.get_card_type_line(p.card_data).to_lower()
				if sing_t == "permanent" or sing_t in tl or want_t in tl:
					count += 1
			return count
	if count == 0 and engine != null:
		if "cards in your hand" in oracle:
			var h_arr: Array = engine.hand_cards if controller == engine.local_player_id else engine.player_hands.get(controller, [])
			count = h_arr.size()
		elif "your life total" in oracle:
			count = maxi(0, int(engine.player_life.get(controller, 0)))
		elif "all graveyards" in oracle:
			var gys: Array = [engine.graveyard_stack]
			for pid in [2, 3, 4]: gys.append(engine.player_graveyards.get(pid, []))
			for gy in gys:
				for c in gy:
					if is_instance_valid(c) and (not ("creature" in oracle) or MagicRules.is_creature(c.card_data, _face_idx(c), c)):
						count += 1
		elif "your graveyard" in oracle:
			var gy: Array = engine.graveyard_stack if controller == engine.local_player_id else engine.player_graveyards.get(controller, [])
			for c in gy:
				if is_instance_valid(c) and (not ("creature" in oracle) or MagicRules.is_creature(c.card_data, _face_idx(c), c)):
					count += 1
	return count

static func _matches_spell_filter(filter_str: String, card_data: Dictionary) -> bool:
	var f := filter_str.strip_edges().to_lower()
	if f.is_empty() or f == "all" or f == "any":
		return true
	var tl := MagicRules.get_card_type_line(card_data).to_lower()
	if "noncreature" in f and "creature" in tl: return false
	if "nonland" in f and "land" in tl: return false
	if "historic" in f and not ("legendary" in tl or "artifact" in tl or "saga" in tl): return false
	var skip := ["that", "you", "cast", "spells", "spell", "cards", "card", "historic", "noncreature", "nonland", "or", "and"]
	if " or " in f:
		var any_or := false
		for part in f.split(" or "):
			if _matches_spell_filter(part, card_data): any_or = true
		return any_or
	for raw_w in f.split(" ", false):
		var w := raw_w.strip_edges()
		if w.is_empty() or w in skip: continue
		if not (w in tl):
			return false
	return true

static func get_alternative_cast_options(card_data: Dictionary, caster_id: int, battlefield_lands: Array, battlefield_non_lands: Array, is_from_hand: bool = true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tl := MagicRules.get_card_type_line(card_data).to_lower()
	if "land" in tl and not ("creature" in tl): return out
	var rx_pay := MagicRules.rx("you may pay (\\{[^\\n]+?\\}) rather than pay the mana cost for (.*?)spells?(?: that)? you cast")
	var rx_free := MagicRules.rx("you may cast (.*?)spells?( from your hand)? without paying their mana costs?")
	for p in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(p) or _get_effective_controller(p) != caster_id: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		if p.has_meta("phased_out") and bool(p.get_meta("phased_out")): continue
		var p_name := str(p.card_data.get("name", "Permanent"))
		var oracle := OracleParser.get_active_oracle_text_for_permanent(p).to_lower()
		for line in oracle.split("\n"):
			var mp := rx_pay.search(line)
			if mp:
				var alt_c := mp.get_string(1).strip_edges().to_upper()
				var flt := mp.get_string(2).strip_edges()
				if _matches_spell_filter(flt, card_data):
					out.append({"label": "Pay %s (%s)" % [alt_c, p_name], "cost": alt_c, "source": p_name})
				continue
			var mf := rx_free.search(line)
			if mf:
				var flt_f := mf.get_string(1).strip_edges()
				var req_hand := not mf.get_string(2).strip_edges().is_empty()
				if req_hand and not is_from_hand: continue
				if _matches_spell_filter(flt_f, card_data):
					out.append({"label": "Pay {0} (%s)" % p_name, "cost": "{0}", "source": p_name})
	if is_from_hand:
		var self_ol := str(MagicRules.get_card_attribute(card_data, "oracle_text", "")).to_lower()
		var self_pa := OracleParser.parse_oracle_text(self_ol)
		var kws_c: Dictionary = self_pa.get("kw_costs", {})
		if kws_c.has("morph"):
			out.append({"label": "Cast Face-Down — Morph ({3})", "cost": "{3}", "tag": "cast_morph"})
		elif kws_c.has("megamorph"):
			out.append({"label": "Cast Face-Down — Megamorph ({3})", "cost": "{3}", "tag": "cast_megamorph"})
		elif kws_c.has("disguise"):
			out.append({"label": "Cast Face-Down — Disguise ({3})", "cost": "{3}", "tag": "cast_disguise"})
	return out

static func apply_offering_cost_reduction(spell_cost: String, sac_cost: String) -> String:
	if sac_cost.strip_edges().is_empty(): return spell_cost
	var sp_col := {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
	var sp_gen := 0
	var rx := MagicRules.rx("\\{([^\\}]+)\\}")
	for m in rx.search_all(spell_cost.to_upper()):
		var s := m.get_string(1).strip_edges()
		if s.is_valid_int(): sp_gen += s.to_int()
		elif sp_col.has(s): sp_col[s] += 1
	var sac_gen := 0
	var sac_col := {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0, "C": 0}
	for m in rx.search_all(sac_cost.to_upper()):
		var s := m.get_string(1).strip_edges()
		if s.is_valid_int(): sac_gen += s.to_int()
		elif sac_col.has(s): sac_col[s] += 1
	for k in sac_col.keys():
		var take: int = mini(int(sp_col[k]), int(sac_col[k]))
		sp_col[k] = int(sp_col[k]) - take
		var leftover: int = int(sac_col[k]) - take
		if leftover > 0:
			sp_gen = maxi(0, sp_gen - leftover)
	sp_gen = maxi(0, sp_gen - sac_gen)
	var res := ""
	if sp_gen > 0: res += "{%d}" % sp_gen
	for k in ["W", "U", "B", "R", "G", "C"]:
		for _i in range(int(sp_col[k])):
			res += "{%s}" % k
	return res if not res.is_empty() else "{0}"

static func get_cost_reduction(card_data: Dictionary, caster_id: int, battlefield_lands: Array, battlefield_non_lands: Array) -> int:
	var tl := MagicRules.get_card_type_line(card_data).to_lower()
	var rx := MagicRules.rx("costs?\\s+\\{(\\d+)\\}\\s+less\\s+to\\s+cast")
	var total_red := 0
	for p in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(p) or _get_effective_controller(p) != caster_id: continue
		var oracle := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		for line in oracle.split("\n"):
			var m := rx.search(line)
			if not m: continue
			var amt := m.get_string(1).to_int()
			var applies := false
			if ("creature spells you cast" in line or "creature spell you cast" in line) and "creature" in tl:
				applies = true
				if "toughness greater than its power" in line:
					var p_val := str(MagicRules.get_card_attribute(card_data, "power", "0")).to_int()
					var t_val := str(MagicRules.get_card_attribute(card_data, "toughness", "0")).to_int()
					if t_val <= p_val:
						applies = false
			elif "artifact spells you cast" in line and "artifact" in tl: applies = true
			elif "enchantment spells you cast" in line and "enchantment" in tl: applies = true
			elif "instant and sorcery spells you cast" in line and ("instant" in tl or "sorcery" in tl): applies = true
			elif "noncreature spells you cast" in line and not ("creature" in tl): applies = true
			elif "spells you cast" in line and not ("creature spells" in line or "artifact spells" in line or "enchantment spells" in line or "instant" in line or "sorcery" in line or "noncreature" in line): applies = true
			if applies: total_red += amt
	var card_ol := str(MagicRules.get_card_attribute(card_data, "oracle_text", "")).to_lower()
	if "affinity for " in card_ol:
		var aff_rx := MagicRules.rx("affinity for ([a-z]+)")
		var am := aff_rx.search(card_ol)
		if am:
			var aff_t := am.get_string(1).strip_edges()
			var singular := aff_t.trim_suffix("s") if aff_t.ends_with("s") else aff_t
			for p in battlefield_lands + battlefield_non_lands:
				if not is_instance_valid(p) or _get_effective_controller(p) != caster_id: continue
				var p_tl := MagicRules.get_card_type_line(p.card_data).to_lower()
				if singular in p_tl:
					total_red += 1
	var self_red_rx := MagicRules.rx("costs?\\s+\\{(\\d+)\\}\\s+less\\s+to\\s+cast\\s+for\\s+each\\s+([a-z]+)")
	var sm_self := self_red_rx.search(card_ol)
	if sm_self:
		var per_amt := sm_self.get_string(1).to_int()
		var obj_w := sm_self.get_string(2).strip_edges().to_lower()
		var obj_sing := obj_w.trim_suffix("s") if obj_w.ends_with("s") else obj_w
		var only_yours_red := "you control" in card_ol
		for p in battlefield_lands + battlefield_non_lands:
			if not is_instance_valid(p): continue
			if only_yours_red and _get_effective_controller(p) != caster_id: continue
			var p_tl := MagicRules.get_card_type_line(p.card_data).to_lower()
			if obj_sing == "creature" and MagicRules.is_creature(p.card_data, _face_idx(p), p):
				total_red += per_amt
			elif obj_sing == "permanent" or obj_sing in p_tl:
				total_red += per_amt

	var und_card_ol := str(MagicRules.get_card_attribute(card_data, "oracle_text", "")).to_lower()
	if "undaunted" in und_card_ol:
		var seen_opps: Array[int] = []
		for p in battlefield_lands + battlefield_non_lands:
			if not is_instance_valid(p): continue
			var po: int = _get_effective_controller(p)
			if po != caster_id and not (po in seen_opps): seen_opps.append(po)
		total_red += maxi(seen_opps.size(), 1)
	return total_red

static func get_cost_increase(card_data: Dictionary, caster_id: int, battlefield_lands: Array, battlefield_non_lands: Array) -> int:
	var tl := MagicRules.get_card_type_line(card_data).to_lower()
	var rx := MagicRules.rx("costs?\\s+\\{(\\d+)\\}\\s+more\\s+to\\s+cast")
	var total_inc := 0
	for p in battlefield_lands + battlefield_non_lands:
		if not is_instance_valid(p): continue
		var p_ctrl := _get_effective_controller(p)
		var oracle := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
		for line in oracle.split("\n"):
			var m := rx.search(line)
			if not m: continue
			var amt := m.get_string(1).to_int()
			var applies := false
			if "spells your opponents cast" in line and p_ctrl != caster_id: applies = true
			elif "noncreature spells cost" in line and not ("creature" in tl): applies = true
			elif "creature spells cost" in line and "creature" in tl: applies = true
			elif "spells cost" in line and not ("opponents" in line): applies = true
			if applies: total_inc += amt
	return total_inc

static func apply_cost_reduction(mana_cost_str: String, reduction: int) -> String:
	if reduction == 0 or mana_cost_str.is_empty(): return mana_cost_str
	if reduction < 0:
		var inc := -reduction
		var rx_inc := MagicRules.rx("\\{(\\d+)\\}")
		var mi := rx_inc.search(mana_cost_str)
		if mi:
			var new_g := mi.get_string(1).to_int() + inc
			return mana_cost_str.substr(0, mi.get_start()) + ("{%d}" % new_g) + mana_cost_str.substr(mi.get_end())
		return ("{%d}" % inc) + mana_cost_str
	var rx := MagicRules.rx("\\{(\\d+)\\}")
	var rem := reduction
	var res := mana_cost_str
	var m := rx.search(res)
	if m:
		var gen := m.get_string(1).to_int()
		var new_gen := maxi(0, gen - rem)
		var rep := ("{%d}" % new_gen) if new_gen > 0 else ""
		res = res.substr(0, m.get_start()) + rep + res.substr(m.get_end())
	return res if not res.is_empty() else "{0}"

static func _matches_anthem_subject(subj: String, target: Node3D, source: Node3D, controller: int) -> bool:
	if target == null or not is_instance_valid(target): return false
	if target.has_meta("phased_out") and bool(target.get_meta("phased_out")): return false
	var s_clean := subj.strip_edges().to_lower()
	if s_clean in ["you", "each player", "each opponent", "opponents", "your opponents"]:
		return false
	if source != null and is_instance_valid(source):
		var src_name := str(source.card_data.get("name", "")).to_lower()
		var src_short := src_name.split(",")[0].strip_edges() if "," in src_name else ""
		if s_clean in ["it", "this creature", "this permanent", "this artifact", "this enchantment", "this land", "this planeswalker", "~"] or (not src_name.is_empty() and s_clean == src_name) or (not src_short.is_empty() and s_clean == src_short):
			return target == source
	if not MagicRules.is_creature(target.card_data, _face_idx(target), target) and not ("permanents" in subj):
		return false
	if "other" in subj and source != null and target == source:
		return false
	var t_ctrl := _get_effective_controller(target)
	var opp_only := ("opponents control" in subj or "opponent controls" in subj or "you don't control" in subj or "opponent's" in subj or "opponents'" in subj)
	var you_only := ("you control" in subj or "your " in subj) and not opp_only
	if you_only and t_ctrl != controller:
		return false
	if opp_only and t_ctrl == controller:
		return false
	if "attacking" in subj and not bool(target.get("is_attacking")):
		return false
	if "blocking" in subj and not bool(target.get("is_blocking")):
		return false
	if "untapped" in subj and bool(target.get("is_tapped")):
		return false
	if (" tapped" in subj or subj.begins_with("tapped")) and not ("untapped" in subj) and not bool(target.get("is_tapped")):
		return false

	var tl := MagicRules.get_effective_type_line(target.card_data, _face_idx(target), target).to_lower()
	var t_changeling := MagicRules.has_changeling(target.card_data, _face_idx(target), target) and MagicRules.is_creature(target.card_data, _face_idx(target), target)
	if "artifact" in subj and not ("nonartifact" in subj or "non-artifact" in subj) and not ("artifact" in tl): return false
	if "enchantment" in subj and not ("nonenchantment" in subj or "non-enchantment" in subj) and not ("enchantment" in tl): return false
	if "legendary" in subj and not ("nonlegendary" in subj or "non-legendary" in subj) and not ("legendary" in tl): return false
	if "nontoken" in subj and "token" in tl: return false
	elif "token" in subj and not ("nontoken" in subj) and not ("token" in tl): return false
	if "equipped" in subj:
		var atts: Variant = target.get("attachments")
		if not (atts is Array) or atts.is_empty(): return false

	var eff_col_words := MagicRules.get_effective_color_words(target.card_data, _face_idx(target), target)
	for col_w in ["white", "blue", "black", "red", "green"]:
		if ("non" + col_w in subj or "non-" + col_w in subj):
			if col_w in eff_col_words: return false
		elif col_w in subj and not (col_w in eff_col_words):
			return false

	if "with a +1/+1 counter" in subj or "with +1/+1 counters" in subj:
		if not ("counter_amount" in target) or int(target.counter_amount) <= 0:
			return false
	if "with " in subj or "without " in subj:
		for kw in GRANTABLE_KEYWORDS:
			if ("without " + kw) in subj and target.has_method("has_keyword") and bool(target.has_keyword(kw)):
				return false
			elif ("with " + kw) in subj and (not target.has_method("has_keyword") or not bool(target.has_keyword(kw))):
				return false

	# Check tribal creature subtypes (e.g. "squirrels", "goblins", "elves", "zombies", "non-zombies")
	var skip_words := ["all", "other", "creatures", "creature", "permanents", "permanent", "you", "your", "don't", "control", "controls", "opponents", "opponent", "opponents'", "opponent's", "that", "each", "on", "it", "them", "a", "an", "counter", "counters", "+1/+1", "the", "battlefield", "in", "play", "with", "without", "attacking", "blocking", "tapped", "untapped", "artifact", "enchantment", "legendary", "token", "nontoken", "equipped", "enchanted", "white", "blue", "black", "red", "green", "and", "or", "non", "flying", "menace", "trample", "haste", "vigilance", "deathtouch", "lifelink", "first", "double", "strike", "reach", "hexproof", "indestructible", "ward"]
	for raw_w in subj.replace(",", " ").split(" ", false):
		var w := raw_w.strip_edges().to_lower()
		if w.is_empty() or w in skip_words: continue
		var is_neg := false
		if w.begins_with("non-") and w.length() > 4:
			is_neg = true; w = w.substr(4)
		elif w.begins_with("non") and w.length() > 5 and not (w in ["nontoken", "nonland", "noncreature"]):
			is_neg = true; w = w.substr(3)
		var stem := w
		var alt_stem := ""
		if stem.ends_with("ves") and stem.length() > 3:
			alt_stem = stem.substr(0, stem.length() - 3) + "f"
			stem = stem.substr(0, stem.length() - 1)
		elif stem.ends_with("ies") and stem.length() > 3:
			alt_stem = stem.substr(0, stem.length() - 3) + "y"
			stem = stem.substr(0, stem.length() - 1)
		elif stem.ends_with("s") and stem.length() > 2:
			stem = stem.substr(0, stem.length() - 1)
		var has_sub: bool = (stem in tl) or (not alt_stem.is_empty() and (alt_stem in tl))
		if is_neg:
			if has_sub or t_changeling: return false
		else:
			if not has_sub and not t_changeling: return false
	return true

static func apply_trinisphere_floor(mana_cost_str: String, battlefield_lands: Array, battlefield_non_lands: Array) -> String:
	var has_trini := false
	for p in battlefield_non_lands + battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield or p.is_tapped: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		var ol := OracleParser.get_active_oracle_text_for_permanent(p).to_lower()
		if "less than three mana to cast" in ol and "costs three mana to cast" in ol:
			has_trini = true
			break
	if not has_trini:
		return mana_cost_str
	var mv := 0
	var gen_m := 0
	var sym_rx := MagicRules.rx("\\{([^\\}]+)\\}")
	var non_gen := ""
	for m in sym_rx.search_all(mana_cost_str.to_upper()):
		var s := m.get_string(1)
		if s.is_valid_int():
			gen_m += s.to_int()
			mv += s.to_int()
		elif s != "X" and s != "Y" and s != "Z":
			mv += 1
			non_gen += "{" + s + "}"
		else:
			non_gen += "{" + s + "}"
	if mv >= 3:
		return mana_cost_str
	var new_gen := gen_m + (3 - mv)
	return ("{%d}" % new_gen if new_gen > 0 else "") + non_gen

static func get_activated_ability_cost_reduction(card_node: Node3D, controller_id: int, battlefield_lands: Array, battlefield_non_lands: Array) -> int:
	if card_node == null or not is_instance_valid(card_node): return 0
	var is_creat := MagicRules.is_creature(card_node.card_data, 0, card_node)
	var total_red := 0
	for p in battlefield_non_lands + battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield: continue
		if "abilities_removed" in p and bool(p.abilities_removed): continue
		var p_ctrl: int = _get_effective_controller(p)
		var ol := OracleParser.get_active_oracle_text_for_permanent(p).to_lower()
		if "activated abilities of" in ol and "cost" in ol and "less to activate" in ol:
			if "you control" in ol and p_ctrl != controller_id: continue
			if "creatures you control" in ol and not is_creat: continue
			if "creature" in ol and not ("noncreature" in ol) and not is_creat: continue
			var r_m := MagicRules.rx("cost \\{(\\d+)\\} less to activate").search(ol)
			if r_m:
				total_red += r_m.get_string(1).to_int()
	return total_red

static func apply_activated_cost_reduction(mana_cost_str: String, reduction: int) -> String:
	if reduction <= 0 or mana_cost_str.is_empty(): return mana_cost_str
	var gen := 0
	var colored := ""
	var sym_rx := MagicRules.rx("\\{([^\\}]+)\\}")
	for m in sym_rx.search_all(mana_cost_str.to_upper()):
		var s := m.get_string(1)
		if s.is_valid_int(): gen += s.to_int()
		else: colored += "{" + s + "}"
	if gen == 0: return mana_cost_str
	var min_gen := 1 if colored.is_empty() else 0
	var new_gen := maxi(min_gen, gen - reduction)
	return ("{%d}" % new_gen if new_gen > 0 else "") + colored
