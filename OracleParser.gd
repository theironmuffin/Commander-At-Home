class_name OracleParser
extends RefCounted

# Regex pattern cache
static var ACTIVATED_REGEX: RegEx
static var TRIGGERED_REGEX: RegEx
static var EQUIP_REGEX: RegEx
static var ENCHANT_REGEX: RegEx
static var REMINDER_REGEX: RegEx
static var PT_MOD_REGEX: RegEx
static var SHOCK_LIFE_REGEX: RegEx
static var FLASHBACK_REGEX: RegEx
static var ESCAPE_REGEX: RegEx
static var UNEARTH_REGEX: RegEx
static var LOYALTY_REGEX: RegEx
static var SAGA_REGEX: RegEx
static var WARD_REGEX: RegEx
static var PROT_REGEX: RegEx
static var CREW_REGEX: RegEx
static var SADDLE_REGEX: RegEx
static var PLOT_REGEX: RegEx
static var MADNESS_REGEX: RegEx
static var SUSPEND_REGEX: RegEx
static var MANA_NUM_REGEX: RegEx
static var MANA_SYM_REGEX: RegEx

static var KEYWORD_LIST: Array[String] = [
	"flying", "first strike", "double strike", "deathtouch", "trample",
	"vigilance", "lifelink", "haste", "reach", "indestructible", "hexproof", "shroud", "menace", "flash",
	"defender", "fear", "intimidate", "skulk", "prowess", "exalted", "infect", "wither", "undying", "persist", "changeling",
	"banding", "flanking", "decayed", "extort", "devoid", "ascend", "soulbond", "partner", "riot", "unleash",
	"battle cry", "melee", "dethrone", "training", "mentor", "enlist", "evolve", "ravenous", "convoke", "improvise",
	"delve", "undaunted", "conspire", "demonstrate", "living weapon", "for mirrodin!", "job select", "read ahead",
	"compleated", "provoke", "ingest", "sunburst", "haunt", "umbra armor", "totem armor", "epic", "cipher",
	"jump-start", "retrace", "harmonize", "gravestorm", "myriad",
	"plainswalk", "islandwalk", "swampwalk", "mountainwalk", "forestwalk", "nonbasic landwalk", "artifact landwalk", "legendary landwalk",
	"start your engines!", "station", "tiered", "hidden agenda", "aftermath", "assist", "space sculptor", "living metal", "increment", "paradigm", "storied"
]

static func _static_init() -> void:
	_ensure_regex_initialized()

static func _ensure_regex_initialized() -> void:
	if ACTIVATED_REGEX == null:
		ACTIVATED_REGEX = RegEx.new()
		ACTIVATED_REGEX.compile("^([^:]+):\\s*(.+)$")

	if TRIGGERED_REGEX == null:
		TRIGGERED_REGEX = RegEx.new()
		TRIGGERED_REGEX.compile("(?i)^(When|Whenever|At)\\s+([^,]+),\\s*(.+)$")

	if EQUIP_REGEX == null:
		EQUIP_REGEX = RegEx.new()
		EQUIP_REGEX.compile("^Equip(?:\\s+([a-zA-Z\\s]+?))?[\\s—-]+(\\{.+\\}|\\d+)$")

	if ENCHANT_REGEX == null:
		ENCHANT_REGEX = RegEx.new()
		ENCHANT_REGEX.compile("^Enchant\\s+(.+)$")

	if REMINDER_REGEX == null:
		REMINDER_REGEX = RegEx.new()
		REMINDER_REGEX.compile("\\s*\\([^)]*\\)")

	if PT_MOD_REGEX == null:
		PT_MOD_REGEX = RegEx.new()
		PT_MOD_REGEX.compile("([+-]\\d+)/([+-]\\d+)")

	if SHOCK_LIFE_REGEX == null:
		SHOCK_LIFE_REGEX = RegEx.new()
		SHOCK_LIFE_REGEX.compile("pay\\s+(\\d+)\\s+life\\.\\s*if you don't,\\s*(?:it|this land)\\s+enters\\s+(?:the battlefield\\s+)?tapped")
	if FLASHBACK_REGEX == null:
		FLASHBACK_REGEX = RegEx.new()
		FLASHBACK_REGEX.compile("^Flashback[\\s—]+(\\{.+?\\}(?:\\{.+?\\})*)")
	if ESCAPE_REGEX == null:
		ESCAPE_REGEX = RegEx.new()
		ESCAPE_REGEX.compile("^Escape[\\s—]+(\\{.+?\\}(?:\\{.+?\\})*)")
	if UNEARTH_REGEX == null:
		UNEARTH_REGEX = RegEx.new()
		UNEARTH_REGEX.compile("^Unearth[\\s—]+(\\{.+?\\}(?:\\{.+?\\})*)")
	if LOYALTY_REGEX == null:
		LOYALTY_REGEX = RegEx.new()
		LOYALTY_REGEX.compile("^\\[?([+\\-−]?(?:\\d+|X))\\]?:\\s*(.+)$")
	if SAGA_REGEX == null:
		SAGA_REGEX = RegEx.new()
		SAGA_REGEX.compile("^([IVX]+(?:,\\s*[IVX]+)*)\\s*[—-]+\\s*(.+)$")
	if WARD_REGEX == null:
		WARD_REGEX = RegEx.new()
		WARD_REGEX.compile("ward[\\s—]+(\\{.+?\\}(?:\\{.+?\\})*|pay\\s+\\d+\\s+life)")
	if PROT_REGEX == null:
		PROT_REGEX = RegEx.new()
		PROT_REGEX.compile("protection from ([a-zA-Z\\s,]+?)(?:$|\\.|,|;)")
		CREW_REGEX = RegEx.new()
		CREW_REGEX.compile("^Crew\\s+(\\d+)")
		SADDLE_REGEX = RegEx.new()
		SADDLE_REGEX.compile("^Saddle\\s+(\\d+)")
		PLOT_REGEX = RegEx.new()
		PLOT_REGEX.compile("^Plot\\s+((?:\\{[^\\}]+\\})+)")
		MADNESS_REGEX = RegEx.new()
		MADNESS_REGEX.compile("^Madness\\s+((?:\\{[^\\}]+\\})+)")
		SUSPEND_REGEX = RegEx.new()
		SUSPEND_REGEX.compile("^Suspend\\s+(\\d+)[\\s—-]+((?:\\{[^\\}]+\\})+)")
		MANA_NUM_REGEX = RegEx.new()
		MANA_NUM_REGEX.compile("(\\d+)")
		MANA_SYM_REGEX = RegEx.new()
		MANA_SYM_REGEX.compile("\\{([A-Z0-9/]+)\\}")

static var _PARSED_ORACLE_CACHE: Dictionary = {}
static var _PARSED_MANA_CACHE: Dictionary = {}

static func parse_oracle_text(oracle_text: String) -> Dictionary:
	_ensure_regex_initialized()
	if _PARSED_ORACLE_CACHE.has(oracle_text):
		return (_PARSED_ORACLE_CACHE[oracle_text] as Dictionary).duplicate(true)

	var parsed_data := {
		"keywords": [],
		"activated_abilities": [],
		"triggered_abilities": [],
		"static_effects": [],
		"enchant_target": "",
		"etb_tapped": {"mode": "none", "condition": "", "pay_life": 0},
		"flashback_cost": "",
		"escape_cost": "",
		"escape_exile_count": 0,
		"unearth_cost": "",
		"modal": {"count": 0, "allow_repeat": false, "modes": []},
		"additional_cost": {"type": "", "target": "", "amount": 0},
		"loyalty_abilities": [],
		"granted_loyalty_abilities": [],
		"granted_commander_abilities": [],
		"granted_attachment_abilities": [],
		"saga_chapters": [],
		"saga_max_chapter": 0,
		"is_class": false,
		"class_max_level": 1,
		"ward_cost": "",
		"kicker_cost": "",
		"multikicker_cost": "",
		"replicate_cost": "",
		"buyback_cost": "",
		"entwine_cost": "",
		"escalate_cost": "",
		"squad_cost": "",
		"offspring_cost": "",
		"has_bargain": false,
		"casualty_power": 0,
		"spree_modes": [],
		"overload_cost": "",
		"cleave_cost": "",
		"evoke_cost": "",
		"dash_cost": "",
		"blitz_cost": "",
		"bestow_cost": "",
		"emerge_cost": "",
		"surge_cost": "",
		"spectacle_cost": "",
		"prowl_cost": "",
		"freerunning_cost": "",
		"impending_count": 0,
		"impending_cost": "",
		"prototype_cost": "",
		"prototype_pt": "",
		"cumulative_upkeep_cost": "",
		"has_rebound": false,
		"echo_cost": "",
		"vanishing_count": 0,
		"has_vanishing": false,
		"fading_count": 0,
		"has_fading": false,
		"has_phasing": false,
		"kw_numbers": {},
		"kw_costs": {},
		"cycling_type": "",
		"affinity_type": "",
		"champion_type": "",
		"level_tiers": [],
		"tiered_modes": [],
		"craft_material": "",
		"case_to_solve": "",
		"case_solved_effect": "",
		"gift_type": "",
		"infinity_effects": [],
		"protection_from": [],
		"hexproof_from": [],
		"crew_cost": 0,
		"saddle_cost": 0,
		"foretell_cost": "",
		"has_storm": false,
		"has_split_second": false,
		"has_cascade": false,
		"discover_n": 0,
		"plot_cost": "",
		"madness_cost": "",
		"suspend_count": 0,
		"suspend_cost": "",
		"companion_text": ""
	}

	if oracle_text.is_empty():
		return parsed_data

	var clean_full := REMINDER_REGEX.sub(oracle_text, "", true).replace("“", '"').replace("”", '"')
	var full_lower := clean_full.to_lower()

	# Check Shockland pattern across sentences first ("you may pay N life. If you don't, it enters tapped.")
	var shock_m := SHOCK_LIFE_REGEX.search(full_lower)
	if shock_m:
		parsed_data["etb_tapped"] = {
			"mode": "shock_pay_life",
			"condition": "",
			"pay_life": shock_m.get_string(1).to_int()
		}

	var in_modal_block := false
	var current_class_level := 1
	var class_lvl_rx := MagicRules.rx("^((?:\\{[^\\}]+\\}|[^:])+?):\\s*Level\\s+(\\d+)\\b")
	var lines := clean_full.split("\n")
	var active_level_tier: Dictionary = {}
	for line in lines:
		var clean_line := line.strip_edges()
		var lv_hdr := MagicRules.rx("^LEVEL\\s+(\\d+)(?:-(\\d+)|(\\+))?$").search(clean_line)
		if lv_hdr:
			var min_l := lv_hdr.get_string(1).to_int()
			var max_l := 999 if not lv_hdr.get_string(3).is_empty() else (lv_hdr.get_string(2).to_int() if not lv_hdr.get_string(2).is_empty() else min_l)
			active_level_tier = {"min_lv": min_l, "max_lv": max_l, "pow": -999, "tou": -999, "oracle": ""}
			parsed_data["level_tiers"].append(active_level_tier)
			continue
		if not active_level_tier.is_empty():
			var lv_pt := MagicRules.rx("^(\\d+)/(\\d+)$").search(clean_line)
			if lv_pt:
				active_level_tier["pow"] = lv_pt.get_string(1).to_int()
				active_level_tier["tou"] = lv_pt.get_string(2).to_int()
				continue
			else:
				active_level_tier["oracle"] = (str(active_level_tier["oracle"]) + "\n" + clean_line).strip_edges()
				continue
		if clean_line.is_empty():
			continue
		var line_lower := clean_line.to_lower()

		# Modal spell header & bulleted modes (CR 700.2)
		if line_lower.begins_with("choose one") or line_lower.begins_with("choose two") or line_lower.begins_with("choose three") or line_lower.begins_with("choose up to"):
			var m_count := 1
			if "two" in line_lower: m_count = 2
			elif "three" in line_lower: m_count = 3
			parsed_data["modal"]["count"] = m_count
			if "choose one or more" in line_lower:
				m_count = 99
				parsed_data["modal"]["count"] = 99
			parsed_data["modal"]["allow_multiple"] = "choose one or more" in line_lower
			parsed_data["modal"]["allow_repeat"] = "same mode more than once" in line_lower
			in_modal_block = true
			continue
		if in_modal_block and (clean_line.begins_with("•") or clean_line.begins_with("- ")):
			var mode_txt := clean_line.trim_prefix("•").trim_prefix("-").strip_edges()
			if not mode_txt.is_empty():
				parsed_data["modal"]["modes"].append(mode_txt)
			continue
		if in_modal_block and not (clean_line.begins_with("•") or clean_line.begins_with("- ")):
			in_modal_block = false

		# Background / Commander granted abilities ("Commander creatures you own have ..." / "Commander creatures you own get +X/+Y and have ...")
		if line_lower.begins_with("commander creatures you own ") or "your commander has " in line_lower or ("commander creatures you own" in line_lower and (" have " in line_lower or " get " in line_lower)):
			var start_i := line_lower.find("get ") if "get " in line_lower else (line_lower.find("have ") + 5 if "have " in line_lower else (line_lower.find("has ") + 4 if "has " in line_lower else 0))
			var inner_grant := clean_line.substr(start_i).strip_edges()
			if not inner_grant.is_empty():
				var g_parsed := parse_oracle_text("")
				var ig_low := inner_grant.to_lower()
				for kw_g in KEYWORD_LIST:
					if kw_g in ig_low and not (kw_g in g_parsed["keywords"]):
						g_parsed["keywords"].append(kw_g)
				g_parsed["pt_boost"] = parse_pt_modifier(inner_grant)
				var base_pt_m := MagicRules.rx("base power and toughness (\\d+)/(\\d+)").search(ig_low)
				if base_pt_m:
					g_parsed["base_pt"] = Vector2i(base_pt_m.get_string(1).to_int(), base_pt_m.get_string(2).to_int())
				# Parse every quoted ability ("Ward—Pay 3 life," and "At the beginning of your upkeep, sacrifice a creature.")
				var q_pos := 0
				var found_quotes := false
				while true:
					var qa := inner_grant.find('"', q_pos)
					if qa == -1: break
					var qb := inner_grant.find('"', qa + 1)
					if qb == -1: break
					found_quotes = true
					var q_sub := inner_grant.substr(qa + 1, qb - qa - 1).strip_edges().trim_suffix(",")
					if not q_sub.is_empty():
						var qp := parse_oracle_text(q_sub)
						for nt in qp.get("triggered_abilities", []): g_parsed["triggered_abilities"].append(nt)
						for na in qp.get("activated_abilities", []): g_parsed["activated_abilities"].append(na)
						for nkw in qp.get("keywords", []):
							if not (nkw in g_parsed["keywords"]): g_parsed["keywords"].append(nkw)
						if not str(qp.get("ward_cost", "")).is_empty():
							g_parsed["ward_cost"] = str(qp["ward_cost"])
					q_pos = qb + 1
				if not found_quotes:
					var qp_full := parse_oracle_text(inner_grant)
					for nt in qp_full.get("triggered_abilities", []): g_parsed["triggered_abilities"].append(nt)
					for na in qp_full.get("activated_abilities", []): g_parsed["activated_abilities"].append(na)
					for nkw in qp_full.get("keywords", []):
						if not (nkw in g_parsed["keywords"]): g_parsed["keywords"].append(nkw)
					if not str(qp_full.get("ward_cost", "")).is_empty():
						g_parsed["ward_cost"] = str(qp_full["ward_cost"])
				parsed_data["granted_commander_abilities"].append(g_parsed)
			continue

		# Aura / Equipment granted abilities ("Enchanted creature..." / "Equipped creature..." — not triggers like "Whenever equipped creature...")
		var is_att_trigger := line_lower.begins_with("when ") or line_lower.begins_with("whenever ") or line_lower.begins_with("at ")
		var is_att_grant := (not is_att_trigger) and not line_lower.begins_with("enchant ") and not line_lower.begins_with("equip") and not line_lower.begins_with("reconfigure") and ("enchanted creature" in line_lower or "equipped creature" in line_lower or "enchanted permanent" in line_lower or "equipped permanent" in line_lower or "enchanted artifact" in line_lower or "enchanted land" in line_lower) and (" has " in line_lower or " gains " in line_lower or " gets " in line_lower or " have " in line_lower)
		if is_att_grant:
			var q_att_pos := 0
			var found_att_q := false
			while true:
				var q1_a := clean_line.find('"', q_att_pos)
				if q1_a == -1: break
				var q2_a := clean_line.find('"', q1_a + 1)
				if q2_a == -1: break
				found_att_q = true
				var inner_att := clean_line.substr(q1_a + 1, q2_a - q1_a - 1).strip_edges()
				if not inner_att.is_empty():
					parsed_data["granted_attachment_abilities"].append(parse_oracle_text(inner_att))
				q_att_pos = q2_a + 1
			if not found_att_q:
				var g_att := parse_oracle_text("")
				var ward_att_m := WARD_REGEX.search(line_lower)
				if ward_att_m:
					g_att["ward_cost"] = ward_att_m.get_string(1).strip_edges().to_upper()
				var prot_att_m := PROT_REGEX.search(line_lower)
				if prot_att_m:
					for p_tok in prot_att_m.get_string(1).strip_edges().replace(" and ", ",").replace(" from ", ",").split(","):
						var pt := p_tok.strip_edges()
						if not pt.is_empty(): g_att["protection_from"].append(pt)
				if not str(g_att.get("ward_cost", "")).is_empty() or not (g_att.get("protection_from", []) as Array).is_empty():
					parsed_data["granted_attachment_abilities"].append(g_att)
			parsed_data["static_effects"].append(clean_line)
			continue

		# Additional cost parsing (CR 601.2b / 601.2f)
		if "as an additional cost to cast" in line_lower:
			if "sacrifice " in line_lower:
				var sac_tgt := "permanent"
				if "creature" in line_lower: sac_tgt = "creature"
				elif "artifact" in line_lower: sac_tgt = "artifact"
				elif "land" in line_lower: sac_tgt = "land"
				parsed_data["additional_cost"] = {"type": "sacrifice", "target": sac_tgt, "amount": 1}
			elif "discard " in line_lower:
				var d_amt := AbilityResolver._extract_number(line_lower, "discard ")
				parsed_data["additional_cost"] = {"type": "discard", "target": "card", "amount": d_amt}
			elif "pay " in line_lower and " life" in line_lower:
				var l_amt := AbilityResolver._extract_number(line_lower, "pay ")
				parsed_data["additional_cost"] = {"type": "pay_life", "target": "life", "amount": l_amt}
			continue

		# ETB Tapped Replacement Checks (Checklands, Fastlands, Slowlands, Taplands)
		if parsed_data["etb_tapped"]["mode"] == "none" and ("enters tapped" in line_lower or "enters the battlefield tapped" in line_lower):
			if "unless " in line_lower:
				var u_idx := line_lower.find("unless ")
				var cond := line_lower.substr(u_idx + 7).strip_edges().trim_suffix(".")
				parsed_data["etb_tapped"] = {"mode": "unless", "condition": cond, "pay_life": 0}
			elif not ("if you don't" in line_lower):
				parsed_data["etb_tapped"] = {"mode": "always", "condition": "", "pay_life": 0}

		# Graveyard casting mechanics: Flashback, Escape, Unearth
		var fb_m := FLASHBACK_REGEX.search(clean_line)
		if fb_m:
			parsed_data["flashback_cost"] = fb_m.get_string(1).strip_edges()
			continue
		var esc_m := ESCAPE_REGEX.search(clean_line)
		if esc_m:
			parsed_data["escape_cost"] = esc_m.get_string(1).strip_edges()
			parsed_data["escape_exile_count"] = AbilityResolver._extract_number(line_lower, "exile ") if "exile " in line_lower else 3
			continue
		var un_m := UNEARTH_REGEX.search(clean_line)
		if un_m:
			parsed_data["unearth_cost"] = un_m.get_string(1).strip_edges()
			continue

		# Planeswalker Loyalty Abilities granted inline in quotes (e.g. Ichormoon Gauntlet)
		if "planeswalkers you control have" in line_lower:
			var gl_rx := MagicRules.rx('["“]\\[?([+\\-−]?(?:\\d+|X))\\]?:\\s*([^"”]+)["”]')
			var gl_matches := gl_rx.search_all(clean_line)
			for gm in gl_matches:
				var gd_str := gm.get_string(1).strip_edges().replace("−", "-")
				var geff_raw := gm.get_string(2).strip_edges()
				parsed_data["granted_loyalty_abilities"].append({
					"delta_str": gd_str,
					"effect_raw": geff_raw,
					"target_requirement": extract_target_requirement(geff_raw)
				})
			if not gl_matches.is_empty():
				continue

		# Planeswalker Loyalty Abilities ([+1]: ..., [-2]: ..., [-X]: ...)
		var loy_m := LOYALTY_REGEX.search(clean_line)
		if loy_m:
			var d_str := loy_m.get_string(1).strip_edges().replace("−", "-")
			var eff_raw := loy_m.get_string(2).strip_edges()
			var loy_dict := {
				"delta_str": d_str,
				"effect_raw": eff_raw,
				"target_requirement": extract_target_requirement(eff_raw)
			}
			if "planeswalkers you control have" in full_lower:
				parsed_data["granted_loyalty_abilities"].append(loy_dict)
			else:
				parsed_data["loyalty_abilities"].append(loy_dict)
			continue

		# Class Level Headers ({COST}: Level N)
		var class_m := class_lvl_rx.search(clean_line)
		if class_m:
			var lvl_cost := class_m.get_string(1).strip_edges()
			var lvl_num := class_m.get_string(2).to_int()
			parsed_data["is_class"] = true
			parsed_data["class_max_level"] = maxi(int(parsed_data["class_max_level"]), lvl_num)
			parsed_data["activated_abilities"].append({
				"cost_raw": lvl_cost,
				"effect_raw": "Level %d" % lvl_num,
				"is_equip": false,
				"is_class_level_up": true,
				"target_level": lvl_num,
				"required_class_level": lvl_num - 1,
				"sorcery_only": true,
				"is_optional": false,
				"target_requirement": ""
			})
			current_class_level = lvl_num
			continue

		# Saga Chapters (I — ..., II, III — ...)
		var saga_m := SAGA_REGEX.search(clean_line)
		if saga_m:
			var rom_str := saga_m.get_string(1).strip_edges()
			var eff_raw := saga_m.get_string(2).strip_edges()
			var chaps: Array[int] = []
			for r_part in rom_str.split(","):
				var ch_num := _roman_to_int(r_part.strip_edges())
				if ch_num > 0:
					chaps.append(ch_num)
					if ch_num > int(parsed_data["saga_max_chapter"]):
						parsed_data["saga_max_chapter"] = ch_num
			if not chaps.is_empty():
				parsed_data["saga_chapters"].append({
					"chapters": chaps,
					"effect_raw": eff_raw,
					"target_requirement": extract_target_requirement(eff_raw)
				})
				continue

		# Ward & Protection from ...
		var is_grant_line := (" have " in line_lower or " has " in line_lower or " gain " in line_lower or " gains " in line_lower) and not line_lower.begins_with("~") and not line_lower.begins_with("this ")
		var ward_m := null if is_grant_line else WARD_REGEX.search(line_lower)
		if ward_m:
			parsed_data["ward_cost"] = ward_m.get_string(1).strip_edges().to_upper()
			if not ("ward" in parsed_data["keywords"]):
				parsed_data["keywords"].append("ward")
		elif line_lower.begins_with("ward — ") or line_lower.begins_with("ward - "):
			var w_part := line_lower.substr(7).split("(")[0].strip_edges().trim_suffix(".")
			parsed_data["ward_cost"] = w_part
			if not ("ward" in parsed_data["keywords"]):
				parsed_data["keywords"].append("ward")
		for kw_pair in [
			["kicker", "kicker_cost"], ["multikicker", "multikicker_cost"],
			["replicate", "replicate_cost"], ["buyback", "buyback_cost"],
			["entwine", "entwine_cost"], ["escalate", "escalate_cost"],
			["squad", "squad_cost"], ["offspring", "offspring_cost"],
			["overload", "overload_cost"], ["cleave", "cleave_cost"],
			["evoke", "evoke_cost"], ["dash", "dash_cost"], ["blitz", "blitz_cost"],
			["bestow", "bestow_cost"], ["surge", "surge_cost"], ["spectacle", "spectacle_cost"],
			["prowl", "prowl_cost"], ["freerunning", "freerunning_cost"]
		]:
			var kw_rx := MagicRules.rx("^" + kw_pair[0] + "\\s+((?:\\{[^\\}]+\\})+)")
			var kwm := kw_rx.search(line_lower)
			if kwm: parsed_data[kw_pair[1]] = kwm.get_string(1).to_upper()
		var em_rx := MagicRules.rx("^emerge(?:\\s+from\\s+[a-z]+)?\\s+((?:\\{[^\\}]+\\})+)")
		var emm := em_rx.search(line_lower)
		if emm: parsed_data["emerge_cost"] = emm.get_string(1).to_upper()
		var imp_rx := MagicRules.rx("^impending\\s+(\\d+)\\s*[—\\-]\\s*((?:\\{[^\\}]+\\})+)")
		var impm := imp_rx.search(line_lower)
		if impm:
			parsed_data["impending_count"] = impm.get_string(1).to_int()
			parsed_data["impending_cost"] = impm.get_string(2).to_upper()
		var proto_rx := MagicRules.rx("^prototype\\s+((?:\\{[^\\}]+\\})+)\\s*[—\\-]\\s*(\\d+/\\d+)")
		var protom := proto_rx.search(line_lower)
		if protom:
			parsed_data["prototype_cost"] = protom.get_string(1).to_upper()
			parsed_data["prototype_pt"] = protom.get_string(2)
		if line_lower == "bargain" or line_lower.begins_with("bargain ("):
			parsed_data["has_bargain"] = true
		var cas_rx := MagicRules.rx("^casualty\\s+(\\d+)")
		var casm := cas_rx.search(line_lower)
		if casm: parsed_data["casualty_power"] = casm.get_string(1).to_int()
		var tier_rx := MagicRules.rx("^[•\\-\\*]?\\s*tier\\s+\\d+\\s*(?:\\(([^\\)]+)\\)|[—\\-]+\\s*((?:\\{[^\\}]+\\})+))\\s*[—\\-]+\\s*(.+)$")
		var tm_mode := tier_rx.search(line_lower)
		if tm_mode:
			var t_c := tm_mode.get_string(1) if not tm_mode.get_string(1).is_empty() else tm_mode.get_string(2)
			parsed_data["tiered_modes"].append({"cost": t_c.to_upper(), "effect_raw": tm_mode.get_string(3).strip_edges()})
			continue
		var cr_rx := MagicRules.rx("^craft\\s+with\\s+([a-z0-9\\s]+?)\\s+((?:\\{[^\\}]+\\})+)")
		var crm := cr_rx.search(line_lower)
		if crm:
			parsed_data["craft_material"] = crm.get_string(1).strip_edges()
			parsed_data["kw_costs"]["craft"] = crm.get_string(2).to_upper()
			if not ("craft" in parsed_data["keywords"]): parsed_data["keywords"].append("craft")
			continue
		var sol_rx := MagicRules.rx("^to\\s+solve\\s*[—-]+\\s*(.+)$")
		var solm := sol_rx.search(line_lower)
		if solm:
			parsed_data["case_to_solve"] = solm.get_string(1).strip_edges()
			continue
		var sol_eff_rx := MagicRules.rx("^solved\\s*[—-]+\\s*(.+)$")
		var soem := sol_eff_rx.search(line_lower)
		if soem:
			parsed_data["case_solved_effect"] = soem.get_string(1).strip_edges()
			if not ("solved" in parsed_data["keywords"]): parsed_data["keywords"].append("solved")
			continue
		var gift_rx := MagicRules.rx("^gift\\s+(?:a|an)\\s+(.+?)(?:$|\\.|\\()")
		var gftm := gift_rx.search(line_lower)
		if gftm:
			parsed_data["gift_type"] = gftm.get_string(1).strip_edges()
			if not ("gift" in parsed_data["keywords"]): parsed_data["keywords"].append("gift")
			continue
		var inf_rx := MagicRules.rx("^(?:∞|infinity)\\s*[—-]+\\s*(.+)$")
		var infm := inf_rx.search(line_lower)
		if infm:
			parsed_data["infinity_effects"].append(infm.get_string(1).strip_edges())
			if not ("infinity" in parsed_data["keywords"]): parsed_data["keywords"].append("infinity")
			continue
		var spree_rx := MagicRules.rx("^\\+\\s*((?:\\{[^\\}]+\\})+)\\s*[—\\-]\\s*(.+)$")
		var spm_mode := spree_rx.search(clean_line)
		if spm_mode:
			parsed_data["spree_modes"].append({"cost": spm_mode.get_string(1).to_upper(), "effect_raw": spm_mode.get_string(2).strip_edges()})
		var cm := CREW_REGEX.search(clean_line)
		if cm: parsed_data["crew_cost"] = cm.get_string(1).to_int()

		var sm := SADDLE_REGEX.search(clean_line)
		if sm: parsed_data["saddle_cost"] = sm.get_string(1).to_int()

		var plm := PLOT_REGEX.search(clean_line)
		if plm: parsed_data["plot_cost"] = plm.get_string(1)

		var mm := MADNESS_REGEX.search(clean_line)
		if mm: parsed_data["madness_cost"] = mm.get_string(1)

		var spm := SUSPEND_REGEX.search(clean_line)
		if spm:
			parsed_data["suspend_count"] = spm.get_string(1).to_int()
			parsed_data["suspend_cost"] = spm.get_string(2)

		if line_lower.begins_with("companion —") or line_lower.begins_with("companion -"):
			parsed_data["companion_text"] = clean_line

		var foretell_rx := MagicRules.rx("^Foretell\\s+((?:\\{[^\\}]+\\})+)")
		var fm := foretell_rx.search(clean_line)
		if fm: parsed_data["foretell_cost"] = fm.get_string(1)

		var disc_rx := MagicRules.rx("(?i)discover\\s+(\\d+)")
		var dm := disc_rx.search(clean_line)
		if dm: parsed_data["discover_n"] = dm.get_string(1).to_int()

		var hf_rx := MagicRules.rx("(?i)hexproof from ([a-zA-Z]+)")
		if not is_grant_line:
			for hfm in hf_rx.search_all(clean_line):
				var h_val := hfm.get_string(1).strip_edges().to_lower()
				if not h_val.is_empty() and not (h_val in parsed_data["hexproof_from"]):
					parsed_data["hexproof_from"].append(h_val)

		if line_lower == "storm" or "storm" in line_lower.split(","):
			parsed_data["has_storm"] = true
		var cu_rx := MagicRules.rx("^cumulative upkeep\\s+((?:\\{[^\\}]+\\})+)")
		var cum := cu_rx.search(line_lower)
		if cum: parsed_data["cumulative_upkeep_cost"] = cum.get_string(1).to_upper()
		var echo_rx := MagicRules.rx("^echo\\s+((?:\\{[^\\}]+\\})+)")
		var echm := echo_rx.search(line_lower)
		if echm: parsed_data["echo_cost"] = echm.get_string(1).to_upper()
		var van_rx := MagicRules.rx("^vanishing(?:\\s+(\\d+))?(?:\\s|\\(|$)")
		var vanm := van_rx.search(line_lower)
		if vanm:
			parsed_data["has_vanishing"] = true
			if not vanm.get_string(1).is_empty(): parsed_data["vanishing_count"] = vanm.get_string(1).to_int()
		var fad_rx := MagicRules.rx("^fading(?:\\s+(\\d+))?(?:\\s|\\(|$)")
		var fadm := fad_rx.search(line_lower)
		if fadm:
			parsed_data["has_fading"] = true
			if not fadm.get_string(1).is_empty(): parsed_data["fading_count"] = fadm.get_string(1).to_int()
		if line_lower == "rebound" or line_lower.begins_with("rebound ("):
			parsed_data["has_rebound"] = true
		if line_lower == "phasing" or line_lower.begins_with("phasing ("):
			parsed_data["has_phasing"] = true
		# CR 702 Parameterized Numeric Keywords
		for num_kw in [
			"rampage", "bushido", "afflict", "bloodthirst", "renown", "poisonous", "toxic",
			"absorb", "modular", "graft", "devour", "tribute", "fabricate", "backup", "frenzy",
			"mobilize", "afterlife", "soulshift", "annihilator", "dredge", "ripple", "hideaway",
			"adapt", "monstrosity", "firebending", "amplify", "teamwork"
		]:
			var n_rx := MagicRules.rx("\\b" + num_kw + "\\s+(\\d+)")
			var nm_k := n_rx.search(line_lower)
			if nm_k:
				parsed_data["kw_numbers"][num_kw] = nm_k.get_string(1).to_int()
				if not (num_kw in parsed_data["keywords"]): parsed_data["keywords"].append(num_kw)
		# CR 702 Parameterized Cost Keywords
		for cost_kw in [
			"cycling", "transmute", "outlast", "scavenge", "embalm", "eternalize", "encore",
			"disturb", "ninjutsu", "reconfigure", "fortify", "morph", "disguise", "megamorph",
			"miracle", "recover", "splice", "sneak", "warp", "mayhem", "web-slinging", "harmonize", "aura swap", "transfigure", "level up", "mutate", "more than meets the eye", "beam me up"
		]:
			var c_rx := MagicRules.rx("^(?:[a-z\\s]*?)?" + cost_kw + "(?:\\s+onto[^\\{]+)?[\\s—\\-]+((?:\\{[^\\}]+\\})+)")
			var cm_k := c_rx.search(line_lower)
			if cm_k:
				parsed_data["kw_costs"][cost_kw] = cm_k.get_string(1).to_upper()
				if cost_kw == "cycling" and line_lower.find("cycling") > 0:
					parsed_data["cycling_type"] = line_lower.substr(0, line_lower.find("cycling")).strip_edges()
				elif cost_kw == "splice":
					var sp_m := MagicRules.rx("splice\\s+onto\\s+([a-z\\s]+?)\\s+\\{").search(line_lower)
					if sp_m:
						parsed_data["splice_type"] = sp_m.get_string(1).strip_edges()
				if not (cost_kw in parsed_data["keywords"]): parsed_data["keywords"].append(cost_kw)
		var awk_rx := MagicRules.rx("^awaken\\s+(\\d+)[\\s—\\-]+((?:\\{[^\\}]+\\})+)")
		var awkm := awk_rx.search(line_lower)
		if awkm:
			parsed_data["kw_numbers"]["awaken"] = awkm.get_string(1).to_int()
			parsed_data["kw_costs"]["awaken"] = awkm.get_string(2).to_upper()
			if not ("awaken" in parsed_data["keywords"]): parsed_data["keywords"].append("awaken")
		var reinf_rx := MagicRules.rx("^reinforce\\s+(\\d+)[\\s—\\-]+((?:\\{[^\\}]+\\})+)")
		var rfm := reinf_rx.search(line_lower)
		if rfm:
			parsed_data["kw_numbers"]["reinforce"] = rfm.get_string(1).to_int()
			parsed_data["kw_costs"]["reinforce"] = rfm.get_string(2).to_upper()
		var aff_rx := MagicRules.rx("affinity for ([a-z\\s]+?)(?:$|\\(|,|\\.)")
		var affm := aff_rx.search(line_lower)
		if affm: parsed_data["affinity_type"] = affm.get_string(1).strip_edges()
		var fc_rx := MagicRules.rx("^forecast\\s*[—-]+\\s*((?:\\{[^\\}]+\\})+),\\s*reveal\\s+[^:]+:\\s*(.+)$")
		var fcm := fc_rx.search(clean_line)
		if fcm:
			parsed_data["forecast_cost"] = fcm.get_string(1).to_upper()
			parsed_data["forecast_effect"] = fcm.get_string(2).strip_edges()
			if not ("forecast" in parsed_data["keywords"]): parsed_data["keywords"].append("forecast")
			continue
		var off_rx := MagicRules.rx("^([a-z\\s]+?)\\s+offering(?:$|\\s|\\(|,|\\.)")
		var offm := off_rx.search(line_lower)
		if offm:
			parsed_data["offering_type"] = offm.get_string(1).strip_edges()
			if not ("offering" in parsed_data["keywords"]): parsed_data["keywords"].append("offering")
		var chp_rx := MagicRules.rx("^champion (?:a |an )?([a-z\\s]+?)(?:$|\\(|,|\\.)")
		var chpm := chp_rx.search(line_lower)
		if chpm: parsed_data["champion_type"] = chpm.get_string(1).strip_edges()
		if line_lower == "split second":
			parsed_data["has_split_second"] = true
		if line_lower == "cascade":
			parsed_data["has_cascade"] = true

		var prot_m := null if is_grant_line else PROT_REGEX.search(line_lower)
		if prot_m:
			var p_raw := prot_m.get_string(1).strip_edges()
			for p_tok in p_raw.replace(" and ", ",").replace(" from ", ",").split(","):
				var pt := p_tok.strip_edges()
				if not pt.is_empty() and not (pt in parsed_data["protection_from"]):
					parsed_data["protection_from"].append(pt)

		# 1. Keyword check (e.g., "Flying, Haste")
		var matched_keywords := _extract_keywords(clean_line)
		if not matched_keywords.is_empty():
			for kw in matched_keywords:
				if not kw in parsed_data["keywords"]:
					parsed_data["keywords"].append(kw)
			continue

		# 2. Enchant keyword (Aura targeting requirement)
		var ench_match := ENCHANT_REGEX.search(clean_line)
		if ench_match:
			parsed_data["enchant_target"] = ench_match.get_string(1).strip_edges().to_lower()
			parsed_data["static_effects"].append(clean_line)
			continue

		# 3. Equip keyword
		var eq_match := EQUIP_REGEX.search(clean_line)
		if eq_match:
			var eq_filter := eq_match.get_string(1).strip_edges().to_lower()
			var eq_cost := eq_match.get_string(2).strip_edges()
			if eq_cost.is_valid_int():
				eq_cost = "{%s}" % eq_cost
			var target_desc := ("target %s you control" % eq_filter) if not eq_filter.is_empty() else "target creature you control"
			parsed_data["activated_abilities"].append({
				"cost_raw": eq_cost,
				"effect_raw": "Attach this permanent to %s." % target_desc,
				"is_equip": true,
				"sorcery_only": true,
				"is_optional": false,
				"target_requirement": target_desc
			})
			continue



		var exh_rx := MagicRules.rx("^exhaust\\s*[—-]+\\s*((?:\\{[^\\}]+\\})+):\\s*(.+)$")
		var e_m := exh_rx.search(line_lower)
		if e_m:
			var e_eff := clean_line.substr(clean_line.find(":") + 1).strip_edges()
			parsed_data["activated_abilities"].append({
				"cost_raw": e_m.get_string(1).to_upper(),
				"effect_raw": e_eff,
				"is_equip": false,
				"is_exhaust": true,
				"required_class_level": current_class_level,
				"sorcery_only": false,
				"is_optional": false,
				"target_requirement": extract_target_requirement(e_eff)
			})
			if not ("exhaust" in parsed_data["keywords"]): parsed_data["keywords"].append("exhaust")
			continue
		var pwr_rx := MagicRules.rx("^power-up\\s*[—-]+\\s*((?:\\{[^\\}]+\\})+):\\s*(.+)$")
		var pm_up := pwr_rx.search(line_lower)
		if pm_up:
			var p_eff := clean_line.substr(clean_line.find(":") + 1).strip_edges()
			parsed_data["activated_abilities"].append({
				"cost_raw": pm_up.get_string(1).to_upper(),
				"effect_raw": p_eff,
				"is_equip": false,
				"is_power_up": true,
				"required_class_level": current_class_level,
				"sorcery_only": false,
				"is_optional": false,
				"target_requirement": extract_target_requirement(p_eff)
			})
			if not ("power-up" in parsed_data["keywords"]): parsed_data["keywords"].append("power-up")
			continue
		var boast_rx := MagicRules.rx("^boast\\s*[—-]+\\s*((?:\\{[^\\}]+\\})+):\\s*(.+)$")
		var b_m := boast_rx.search(line_lower)
		if b_m:
			var b_eff := clean_line.substr(clean_line.find(":") + 1).strip_edges()
			parsed_data["activated_abilities"].append({
				"cost_raw": b_m.get_string(1).to_upper(),
				"effect_raw": b_eff,
				"is_equip": false,
				"is_boast": true,
				"required_class_level": current_class_level,
				"sorcery_only": false,
				"is_optional": false,
				"target_requirement": extract_target_requirement(b_eff)
			})
			if not ("boast" in parsed_data["keywords"]): parsed_data["keywords"].append("boast")
			continue

		# 4. Activated Ability check ("Cost: Effect") — skip static grant lines like 'Creatures you control have "{T}: ..."'
		var is_quoted_grant: bool = ('"' in clean_line) and (' have "' in line_lower or ' has "' in line_lower or clean_line.find('"') < clean_line.find(':'))
		var act_match := null if is_quoted_grant else ACTIVATED_REGEX.search(clean_line)
		if act_match:
			var eff := act_match.get_string(2).strip_edges()
			parsed_data["activated_abilities"].append({
				"cost_raw": act_match.get_string(1).strip_edges(),
				"effect_raw": eff,
				"is_equip": false,
				"required_class_level": current_class_level,
				"sorcery_only": "activate only as a sorcery" in eff.to_lower(),
				"is_optional": "you may " in eff.to_lower(),
				"target_requirement": extract_target_requirement(eff)
			})
			continue

		# Visit — <effect> (Attractions CR 701.49 / 717)
		var visit_rx := MagicRules.rx("^visit\\s*[—-]+\\s*(.+)$")
		var visit_m := visit_rx.search(clean_line)
		if visit_m:
			var v_eff := visit_m.get_string(1).strip_edges()
			parsed_data["triggered_abilities"].append({
				"condition_type": "VISIT",
				"trigger_event_raw": "visit",
				"effect_raw": v_eff,
				"required_class_level": current_class_level,
				"is_optional": "you may " in v_eff.to_lower(),
				"target_requirement": extract_target_requirement(v_eff)
			})
			continue

		# 5. Triggered Ability check ("When/Whenever/At ..., ...")
		var trig_match := TRIGGERED_REGEX.search(clean_line)
		if trig_match:
			var ev_raw := trig_match.get_string(2).strip_edges()
			var eff := trig_match.get_string(3).strip_edges()
			var ev_check_l := ev_raw.to_lower()
			var has_ev_verb := ("enters" in ev_check_l or "dies" in ev_check_l or "attacks" in ev_check_l or "blocks" in ev_check_l or "deals " in ev_check_l or "casts" in ev_check_l or "cast " in ev_check_l or "draws" in ev_check_l or "draw " in ev_check_l or "gains" in ev_check_l or "loses" in ev_check_l or "sacrifice" in ev_check_l or "discard" in ev_check_l or "tap" in ev_check_l or "untap" in ev_check_l or "leaves" in ev_check_l or "transforms" in ev_check_l or "beginning of" in ev_check_l or "cycle" in ev_check_l or "roll" in ev_check_l or "put into" in ev_check_l or "becomes" in ev_check_l or "connive" in ev_check_l)
			if not has_ev_verb and "," in eff:
				var nc_name := eff.find(",")
				ev_raw += ", " + eff.substr(0, nc_name).strip_edges()
				eff = eff.substr(nc_name + 1).strip_edges()
			if "transforms into " in ev_raw.to_lower() and "," in eff:
				var nc_idx := eff.find(",")
				var head_p := eff.substr(0, nc_idx).strip_edges()
				var hl := head_p.to_lower()
				if not ("target " in hl or "draw " in hl or "create " in hl or "gain " in hl or "destroy " in hl or "exile " in hl or "put " in hl or "you " in hl):
					ev_raw += ", " + head_p
					eff = eff.substr(nc_idx + 1).strip_edges()
			var eff_low_chk := eff.to_lower()
			if (eff_low_chk.begins_with("except ") or eff_low_chk.begins_with("other than ")) and "," in eff:
				var exc_c_idx := eff.find(",")
				ev_raw += ", " + eff.substr(0, exc_c_idx).strip_edges()
				eff = eff.substr(exc_c_idx + 1).strip_edges()
			parsed_data["triggered_abilities"].append({
				"condition_type": trig_match.get_string(1).strip_edges(),
				"trigger_event_raw": ev_raw,
				"effect_raw": eff,
				"required_class_level": current_class_level,
				"is_optional": "you may " in eff.to_lower(),
				"target_requirement": extract_target_requirement(eff)
			})
			continue

		# 6. Fallback: Static / Continuous ability
		parsed_data["static_effects"].append(clean_line)

	if _PARSED_ORACLE_CACHE.size() > 2048:
		_PARSED_ORACLE_CACHE.clear()
	_PARSED_ORACLE_CACHE[oracle_text] = parsed_data.duplicate(true)
	return parsed_data

static func get_active_oracle_text_for_permanent(card_node: Node3D) -> String:
	if card_node == null or not is_instance_valid(card_node):
		return ""
	if MagicRules.is_room(card_node.card_data):
		var unlocked: Array = card_node.get("unlocked_rooms") if ("unlocked_rooms" in card_node and card_node.get("unlocked_rooms") is Array) else []
		var room_lines: Array[String] = []
		for u_idx in unlocked:
			var r_txt := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", int(u_idx))).strip_edges()
			if not r_txt.is_empty():
				room_lines.append(r_txt)
		return "\n".join(room_lines)
	var f_idx: int = int(card_node.get("active_face_index")) if ("active_face_index" in card_node) else 0
	var raw_oracle := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", f_idx))
	if raw_oracle.is_empty():
		return ""
	var pa: Dictionary = card_node.get("parsed_abilities") if ("parsed_abilities" in card_node and card_node.get("parsed_abilities") is Dictionary) else {}
	if not bool(pa.get("is_class", false)):
		return raw_oracle
	var cur_lvl: int = int(card_node.get("class_level")) if ("class_level" in card_node) else 1
	var class_lvl_rx := MagicRules.rx("^((?:\\{[^\\}]+\\}|[^:])+?):\\s*Level\\s+(\\d+)\\b")
	var clean_full := REMINDER_REGEX.sub(raw_oracle, "", true).replace("“", '"').replace("”", '"')
	var active_lines: Array[String] = []
	var sec_lvl := 1
	for line in clean_full.split("\n"):
		var cl := line.strip_edges()
		if cl.is_empty(): continue
		var cm := class_lvl_rx.search(cl)
		if cm:
			sec_lvl = cm.get_string(2).to_int()
			continue
		if sec_lvl <= cur_lvl:
			active_lines.append(cl)
	return "\n".join(active_lines)

static func extract_target_requirements(text: String) -> Array[String]:
	_ensure_regex_initialized()
	var reqs: Array[String] = []
	var clean := REMINDER_REGEX.sub(text, "", true)
	var lower := clean.to_lower()
	var pos := 0
	while true:
		var idx := lower.find("target ", pos)
		if idx == -1:
			break
		var sub := lower.substr(idx + 7).strip_edges()
		for stop_word in [".", " until ", " gets ", " gains ", " deals ", " fights ", " fight ", " and ", " to ", " with "]:
			if stop_word == " with " and ("graveyard" in sub or "exile" in sub):
				continue
			var s_idx := sub.find(stop_word)
			if s_idx != -1:
				sub = sub.substr(0, s_idx).strip_edges()
		var c_idx := sub.find(",")
		if c_idx != -1:
			var after_c := sub.substr(c_idx + 1).strip_edges()
			var is_type_list := after_c.begins_with("or ") or after_c.begins_with("instant") or after_c.begins_with("sorcery") or after_c.begins_with("artifact") or after_c.begins_with("enchantment") or after_c.begins_with("creature") or after_c.begins_with("planeswalker") or after_c.begins_with("land")
			if not is_type_list:
				sub = sub.substr(0, c_idx).strip_edges()
		if not sub.is_empty():
			reqs.append(sub)
		pos = idx + 7
	if reqs.is_empty() and "earthbend " in lower:
		reqs.append("land you control")
	return reqs

static func extract_target_requirement(text: String) -> String:
	var reqs := extract_target_requirements(text)
	return reqs[0] if not reqs.is_empty() else ""

static func count_required_targets(text: String) -> int:
	_ensure_regex_initialized()
	var clean := REMINDER_REGEX.sub(text, "", true).to_lower()
	if not ("target " in clean):
		if "earthbend " in clean:
			return 1
		return 0
	if "up to " in clean or "any number of target" in clean:
		var idx_up := clean.find("up to ")
		var idx_tg := clean.find("target ")
		if (idx_up != -1 and idx_up < idx_tg and idx_tg - idx_up < 24) or "any number of target" in clean:
			return 0
	var max_cnt := 1
	if "two target" in clean: max_cnt = maxi(max_cnt, 2)
	elif "three target" in clean: max_cnt = maxi(max_cnt, 3)
	elif "four target" in clean: max_cnt = maxi(max_cnt, 4)
	elif "five target" in clean: max_cnt = maxi(max_cnt, 5)
	var occ := 0
	var pos := 0
	while true:
		pos = clean.find("target ", pos)
		if pos == -1: break
		occ += 1
		pos += 7
	return maxi(max_cnt, occ)

static func extract_target_zone(requirement: String) -> String:
	var r := requirement.to_lower()
	if "graveyard" in r:
		return "graveyard"
	if "exile" in r:
		return "exile"
	if "spell" in r or "activated ability" in r or "triggered ability" in r:
		return "stack"
	return "battlefield"

static func _extract_keywords(line: String) -> Array[String]:
	var found: Array[String] = []
	var parts := line.to_lower().split(",")
	for part in parts:
		var candidate := part.strip_edges()
		if candidate in KEYWORD_LIST:
			found.append(candidate)
	if found.size() == parts.size():
		return found
	return []

static func parse_pt_modifier(text: String) -> Vector2i:
	_ensure_regex_initialized()
	var m := PT_MOD_REGEX.search(text)
	if m:
		return Vector2i(m.get_string(1).to_int(), m.get_string(2).to_int())
	return Vector2i.ZERO

static func count_x_in_mana_cost(mana_cost: String) -> int:
	var upper := mana_cost.to_upper()
	var count := 0
	var idx := 0
	while true:
		idx = upper.find("{X}", idx)
		if idx == -1: break
		count += 1
		idx += 3
	return count

static func substitute_x_in_text(text: String, x_val: int) -> String:
	var rx := MagicRules.rx("(?<![A-Za-z0-9])([+-]?)X(?![A-Za-z0-9])")
	var x_str := str(x_val)
	var res := text
	var matches := rx.search_all(res)
	for i in range(matches.size() - 1, -1, -1):
		var m: RegExMatch = matches[i]
		var sign_str := m.get_string(1)
		var start := m.get_start()
		var end := m.get_end()
		res = res.substr(0, start) + sign_str + x_str + res.substr(end)
	return res

static func _roman_to_int(roman: String) -> int:
	var map := {"I": 1, "II": 2, "III": 3, "IV": 4, "V": 5, "VI": 6}
	return int(map.get(roman.to_upper(), 0))


static func parse_mana_abilities(card_data: Dictionary, card_node: Node = null) -> Array[Dictionary]:
	_ensure_regex_initialized()
	var out: Array[Dictionary] = []
	if card_node != null and is_instance_valid(card_node) and card_node.has_meta("blood_moon_replaced") and bool(card_node.get_meta("blood_moon_replaced")):
		out.append({
			"label": "{T}: Add {R}",
			"colors": ["R"] as Array[String],
			"amount": 1,
			"fixed_combo": [] as Array[String],
			"tap_cost": true,
			"mana_cost": "",
			"life_cost": 0,
			"sac_cost": false,
			"restriction": "",
			"restriction_text": ""
		})
		return out

	var tl := MagicRules.get_card_type_line(card_data).to_lower()
	if card_node != null and is_instance_valid(card_node) and "type_overrides" in card_node:
		for ov in card_node.type_overrides:
			tl += " " + str(ov).to_lower()

	var oracle := str(MagicRules.get_card_attribute(card_data, "oracle_text", ""))
	var tap_trigger_damage := 0
	var tap_num_rx := MANA_NUM_REGEX
	for t_line in oracle.split("\n"):
		var tl_c := REMINDER_REGEX.sub(t_line, "", true).strip_edges().to_lower()
		if "becomes tapped" in tl_c and "deals " in tl_c and ("damage to you" in tl_c or "damage to its controller" in tl_c):
			var tm := tap_num_rx.search(tl_c.substr(tl_c.find("deals ")))
			if tm: tap_trigger_damage += tm.get_string(1).to_int()
	var sym_rx := MANA_SYM_REGEX
	var num_rx := MANA_NUM_REGEX

	var chosen_type: String = str(card_node.get_meta("chosen_creature_type")) if (card_node != null and is_instance_valid(card_node) and card_node.has_meta("chosen_creature_type")) else ""
	var chosen_color: String = str(card_node.get_meta("chosen_color")) if (card_node != null and is_instance_valid(card_node) and card_node.has_meta("chosen_color")) else ""
	var mana_cache_key := "%s|%s|%s|%s" % [tl, oracle, chosen_type, chosen_color]
	if _PARSED_MANA_CACHE.has(mana_cache_key):
		var cached_m: Array = _PARSED_MANA_CACHE[mana_cache_key]
		var copy_m: Array[Dictionary] = []
		for item in cached_m:
			var d_item: Dictionary = (item as Dictionary).duplicate(true)
			if bool(d_item.get("dynamic_each_color", false)) and card_node != null and is_instance_valid(card_node):
				_resolve_dynamic_each_color_ability(d_item, card_node)
			copy_m.append(d_item)
		return copy_m

	var seen_keys := {}
	var basic_map := {"plains": "W", "island": "U", "swamp": "B", "mountain": "R", "forest": "G"}
	for b_sub in basic_map.keys():
		if b_sub in tl:
			var col_c: String = basic_map[b_sub]
			var key := "basic_" + col_c
			if not seen_keys.has(key):
				seen_keys[key] = true
				out.append({
					"label": "{T}: Add {%s}" % col_c,
					"colors": [col_c] as Array[String],
					"amount": 1,
					"fixed_combo": [] as Array[String],
					"tap_cost": true,
					"mana_cost": "",
					"life_cost": 0,
					"sac_cost": false,
					"restriction": "",
					"restriction_text": ""
				})

	for raw_line in oracle.split("\n"):
		var clean_line := REMINDER_REGEX.sub(raw_line, "", true).strip_edges()
		if clean_line.is_empty(): continue
		var lower := clean_line.to_lower()
		var colon_idx := clean_line.find(":")
		if colon_idx == -1 or not ("add " in lower):
			continue
		var cost_part := clean_line.substr(0, colon_idx).strip_edges()
		var cost_lower := cost_part.to_lower()
		var eff_part := clean_line.substr(colon_idx + 1).strip_edges()
		var eff_lower := eff_part.to_lower()
		if not ("add " in eff_lower):
			continue

		var tap_cost := "{t}" in cost_lower
		var sac_cost := "sacrifice" in cost_lower
		var mana_cost := ""
		for m in sym_rx.search_all(cost_part.to_upper()):
			var s := m.get_string(1)
			if s != "T" and s != "Q":
				mana_cost += "{" + s + "}"

		var life_cost := tap_trigger_damage if tap_cost else 0
		if "pay " in cost_lower and " life" in cost_lower:
			var lm := num_rx.search(cost_lower.substr(cost_lower.find("pay ")))
			if lm: life_cost += lm.get_string(1).to_int()
		if "deals " in eff_lower and ("damage to you" in eff_lower or "damage to its controller" in eff_lower):
			var dm := num_rx.search(eff_lower.substr(eff_lower.find("deals ")))
			if dm: life_cost += dm.get_string(1).to_int()
		if "lose " in eff_lower and " life" in eff_lower:
			var lom := num_rx.search(eff_lower.substr(eff_lower.find("lose ")))
			if lom: life_cost += lom.get_string(1).to_int()

		var restriction := ""
		var restriction_text := ""
		if "spend this mana only to cast" in eff_lower:
			if "chosen type" in eff_lower or "chosen creature type" in eff_lower:
				restriction = "chosen_type"
				restriction_text = "Only for %s spells" % (chosen_type if not chosen_type.is_empty() else "chosen type")
			elif "creature" in eff_lower:
				restriction = "creature"
				restriction_text = "Only for Creature spells"
			elif "artifact" in eff_lower:
				restriction = "artifact"
				restriction_text = "Only for Artifact spells"
			elif "instant or sorcery" in eff_lower:
				restriction = "instant_or_sorcery"
				restriction_text = "Only for Instant/Sorcery"
			elif "commander" in eff_lower:
				restriction = "commander"
				restriction_text = "Only for Commander"
			elif "enchantment" in eff_lower:
				restriction = "enchantment"
				restriction_text = "Only for Enchantment spells"
			elif "planeswalker" in eff_lower:
				restriction = "planeswalker"
				restriction_text = "Only for Planeswalker spells"
			elif "legendary" in eff_lower:
				restriction = "legendary"
				restriction_text = "Only for Legendary spells"
			elif "multicolored" in eff_lower:
				restriction = "multicolored"
				restriction_text = "Only for Multicolored spells"
		elif "can't be spent to cast a nonartifact spell" in eff_lower:
			restriction = "non_nonartifact"
			restriction_text = "Not for Nonartifact spells"
		elif "can't be spent to cast a creature spell" in eff_lower:
			restriction = "non_creature"
			restriction_text = "Not for Creature spells"
		elif "spend this mana only to activate" in eff_lower or "only on activated abilities" in eff_lower:
			restriction = "activated"
			restriction_text = "Only for Activated abilities"

		var colors: Array[String] = []
		var fixed_combo: Array[String] = []
		var amount := 1
		var is_dynamic_each_color := false
		var each_color_scope := "permanents_you_control" 

		if "two mana" in eff_lower: amount = 2
		elif "three mana" in eff_lower: amount = 3
		elif "four mana" in eff_lower: amount = 4
		elif "five mana" in eff_lower: amount = 5
		var syms: Array[String] = []
		for m in sym_rx.search_all(eff_part.to_upper()):
			var sym := m.get_string(1)
			if sym in ["W", "U", "B", "R", "G", "C"]:
				syms.append(sym)
		var add_clause_lower := eff_lower.split(".")[0]
		if "of the chosen color" in eff_lower and not chosen_color.is_empty():
			if " or " in add_clause_lower and not syms.is_empty():
				for s in syms:
					if not (s in colors): colors.append(s)
				if not (chosen_color in colors):
					colors.append(chosen_color)
			else:
				colors = [chosen_color] as Array[String]
		elif "for each color" in eff_lower and ("that color" in eff_lower or "one mana" in eff_lower):
			is_dynamic_each_color = true
			if "among creatures you control" in eff_lower or "among creature permanents you control" in eff_lower:
				each_color_scope = "creatures_you_control"
			elif "among nonland permanents you control" in eff_lower:
				each_color_scope = "nonland_permanents_you_control"
			elif "among permanents" in eff_lower and not ("you control" in eff_lower):
				each_color_scope = "permanents_all"
			else:
				each_color_scope = "permanents_you_control"
		elif "any color" in eff_lower or "any one color" in eff_lower or "mana of any" in eff_lower:
			colors = ["W", "U", "B", "R", "G"] as Array[String]
		else:
			if " or " in add_clause_lower:
				var first_opt := eff_part.split(".")[0].split(",")[0].split(" or ")[0].to_upper()
				var opt_cnt := sym_rx.search_all(first_opt).size()
				if opt_cnt > 1: amount = opt_cnt
				for s in syms:
					if not (s in colors): colors.append(s)
			elif syms.size() == 1:
				colors = [syms[0]] as Array[String]
			elif syms.size() > 1:
				var all_same := true
				for s in syms:
					if s != syms[0]: all_same = false; break
				if all_same:
					colors = [syms[0]] as Array[String]
					amount = syms.size()
				else:
					fixed_combo = syms
					colors = syms.duplicate()

		if colors.is_empty() and fixed_combo.is_empty() and not is_dynamic_each_color:
			continue

		var sig := "%s|%s|%d|%s|%d|%s|%s|%s" % [",".join(colors), ",".join(fixed_combo), amount, mana_cost, life_cost, restriction, str(is_dynamic_each_color), each_color_scope]
		if seen_keys.has(sig): continue
		seen_keys[sig] = true
		if colors.size() == 1 and seen_keys.has("basic_" + colors[0]) and mana_cost.is_empty() and life_cost == 0 and not sac_cost and restriction.is_empty() and amount == 1:
			continue

		var cost_desc_parts: Array[String] = []
		if tap_cost: cost_desc_parts.append("{T}")
		if not mana_cost.is_empty(): cost_desc_parts.append(mana_cost)
		if life_cost > 0: cost_desc_parts.append("Pay %d life" % life_cost)
		if sac_cost: cost_desc_parts.append("Sacrifice")
		var cost_str := ", ".join(cost_desc_parts) if not cost_desc_parts.is_empty() else "Free"
		var out_str := ""
		if is_dynamic_each_color:
			out_str = "1 mana per color"
		elif not fixed_combo.is_empty():
			for fc in fixed_combo: out_str += "{" + fc + "}"
		elif colors.size() == 5 and "any color" in eff_lower:
			out_str = "Any Color"
		else:
			var p_arr: Array[String] = []
			for c in colors: p_arr.append("{" + c + "}")
			out_str = " or ".join(p_arr)
			if amount > 1: out_str = "%dx %s" % [amount, out_str]
		var full_lbl := "%s: Add %s" % [cost_str, out_str]
		if not restriction_text.is_empty():
			full_lbl += " (" + restriction_text + ")"

		out.append({
			"label": full_lbl,
			"colors": colors,
			"amount": amount,
			"fixed_combo": fixed_combo,
			"tap_cost": tap_cost,
			"mana_cost": mana_cost,
			"life_cost": life_cost,
			"sac_cost": sac_cost,
			"cost_raw": cost_part,
			"restriction": restriction,
			"restriction_text": restriction_text,
			"chosen_type": chosen_type,
			"commander_identity": ("commander's color identity" in eff_lower or "commanders' color identities" in eff_lower),
			"commander_etb_counters": ("spend this mana to cast your commander" in eff_lower and "additional +1/+1 counter" in eff_lower),
			"dynamic_each_color": is_dynamic_each_color,
			"each_color_scope": each_color_scope,
			"cost_str": cost_str
		})

	if _PARSED_MANA_CACHE.size() > 2048:
		_PARSED_MANA_CACHE.clear()
	var to_store: Array = []
	for item in out:
		to_store.append(item.duplicate(true))
	_PARSED_MANA_CACHE[mana_cache_key] = to_store
	if card_node != null and is_instance_valid(card_node):
		for ab_item in out:
			if bool(ab_item.get("dynamic_each_color", false)):
				_resolve_dynamic_each_color_ability(ab_item, card_node)
	return out

static func _resolve_dynamic_each_color_ability(ab_item: Dictionary, card_node: Node) -> void:
	if card_node == null or not is_instance_valid(card_node) or not card_node.is_inside_tree() or card_node.get_tree() == null:
		return
	var eng: Node = card_node.get_tree().current_scene
	if eng == null or not ("battlefield_lands" in eng) or not ("battlefield_non_lands" in eng):
		return
	var ctrl_id: int = eng.get_card_controller_id(card_node) if eng.has_method("get_card_controller_id") else 1
	var scope: String = str(ab_item.get("each_color_scope", "permanents_you_control"))
	var word_to_sym := {"white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"}
	var found := {}
	for p in eng.battlefield_lands + eng.battlefield_non_lands:
		if not is_instance_valid(p) or not bool(p.get("is_on_battlefield")):
			continue
		if scope != "permanents_all" and eng.has_method("get_card_controller_id") and int(eng.get_card_controller_id(p)) != ctrl_id:
			continue
		var f_idx: int = int(p.get("active_face_index")) if p.get("active_face_index") != null else 0
		if scope == "creatures_you_control" and not MagicRules.is_creature(p.card_data, f_idx, p):
			continue
		elif scope == "nonland_permanents_you_control" and MagicRules.is_land(p.card_data, f_idx):
			continue
		for cw in MagicRules.get_effective_color_words(p.card_data, f_idx, p):
			var sym: String = str(word_to_sym.get(str(cw).to_lower(), ""))
			if not sym.is_empty():
				found[sym] = true
	var combo: Array[String] = []
	for c in ["W", "U", "B", "R", "G"]:
		if found.has(c):
			combo.append(c)
	ab_item["fixed_combo"] = combo
	ab_item["colors"] = combo.duplicate()
	ab_item["amount"] = combo.size()
	var cost_s: String = str(ab_item.get("cost_str", "{T}"))
	if combo.is_empty():
		ab_item["label"] = "%s: Add nothing (0 colors)" % cost_s
	else:
		var syms_s := ""
		for c in combo: syms_s += "{" + c + "}"
		ab_item["label"] = "%s: Add %s" % [cost_s, syms_s]

static func combine_mana_costs(cost_a: String, cost_b: String) -> String:
	var gen := 0
	var syms := ""
	var rx := MagicRules.rx("\\{([^\\}]+)\\}")
	for c_str in [cost_a, cost_b]:
		for m in rx.search_all(c_str):
			var s := m.get_string(1).to_upper()
			if s.is_valid_int():
				gen += s.to_int()
			else:
				syms += "{%s}" % s
	return (("{%d}" % gen) if gen > 0 else "") + syms

static func multiply_mana_cost(cost: String, times: int) -> String:
	if times <= 0 or cost.is_empty(): return ""
	var out := ""
	for _i in range(times):
		out = combine_mana_costs(out, cost)
	return out

static func apply_overload_text(oracle_text: String) -> String:
	var rx := MagicRules.rx("(?i)\\btarget\\b")
	return rx.sub(oracle_text, "each", true)

static func apply_cleave_text(oracle_text: String) -> String:
	var rx := MagicRules.rx("\\[[^\\]]*\\]")
	var cleaned := rx.sub(oracle_text, "", true)
	while "  " in cleaned:
		cleaned = cleaned.replace("  ", " ")
	return cleaned.strip_edges()

static func extract_division_spec(text_lower: String) -> Dictionary:
	var is_dmg := "divided as you choose among" in text_lower
	var is_cnt := ("distribute " in text_lower and " among " in text_lower and "counter" in text_lower)
	if not is_dmg and not is_cnt:
		return {}
	var total_amt := 0
	var is_x := false
	if is_dmg:
		var dm := MagicRules.rx("deals (\\d+|x) damage divided as you choose").search(text_lower)
		if dm:
			var v := dm.get_string(1)
			if v == "x": is_x = true
			else: total_amt = v.to_int()
	else:
		var cm := MagicRules.rx("distribute (\\d+|one|two|three|four|five|six|seven|eight|nine|ten|x) ").search(text_lower)
		if cm:
			var v2 := cm.get_string(1)
			var w_map := {"one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10}
			if v2 == "x": is_x = true
			elif v2 in w_map: total_amt = int(w_map[v2])
			else: total_amt = v2.to_int()
	var max_tgts := 3
	if "one, two, or three" in text_lower or "up to three" in text_lower or "three target" in text_lower: max_tgts = 3
	elif "one or two" in text_lower or "up to two" in text_lower or "two target" in text_lower: max_tgts = 2
	elif "up to four" in text_lower or "four target" in text_lower: max_tgts = 4
	elif "any number of" in text_lower: max_tgts = 6
	return {"kind": "damage" if is_dmg else "counters", "amount": total_amt, "is_x": is_x, "max_targets": max_tgts}
