class_name HUDZoneAndAbilityMenus
extends RefCounted

var hud: HUDManager = null
var engine: Node = null

func setup(p_hud: HUDManager) -> void:
	hud = p_hud
	engine = p_hud.engine

func open_zone_viewer(zone_title: String, zone_cards: Array, zone_owner_id: int = 1, on_card_chosen: Callable = Callable()) -> void:
	if zone_cards.is_empty() or (hud.search_canvas and hud.search_canvas.is_inside_tree()): return

	hud.search_canvas = CanvasLayer.new()
	hud.search_canvas.layer = 100
	engine.add_child(hud.search_canvas)

	var bg_overlay := ColorRect.new()
	bg_overlay.color = Color(0, 0, 0, 0.75)
	bg_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.search_canvas.add_child(bg_overlay)
	bg_overlay.gui_input.connect(func(event):
		if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
			hud.search_canvas.queue_free()
			hud.search_canvas = null
	)

	var center_container := CenterContainer.new()
	center_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.search_canvas.add_child(center_container)

	var panel := PanelContainer.new()
	var vp_zv := engine.get_viewport().get_visible_rect().size
	panel.custom_minimum_size = Vector2(minf(1000.0, vp_zv.x - 24.0), minf(680.0, vp_zv.y - 28.0))
	center_container.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 15)
	panel.add_child(vbox)

	var header_hbox := HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 15)
	vbox.add_child(header_hbox)

	var title_lbl := Label.new()
	title_lbl.text = zone_title.to_upper() + " VIEWER"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_hbox.add_child(title_lbl)

	var search_input := LineEdit.new()
	search_input.placeholder_text = "Filter by name or text..."
	search_input.custom_minimum_size = Vector2(250, 36)
	search_input.clear_button_enabled = true
	header_hbox.add_child(search_input)

	var close_btn := Button.new()
	close_btn.text = "✕  CLOSE"
	close_btn.custom_minimum_size = Vector2(110, 36)
	close_btn.visible = not ("DISCARD" in zone_title.to_upper())
	close_btn.pressed.connect(func():
		hud.search_canvas.queue_free()
		hud.search_canvas = null
	)
	header_hbox.add_child(close_btn)

	vbox.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 15)
	grid.add_theme_constant_override("v_separation", 15)
	scroll.add_child(grid)

	var card_button_map := {}

	for i in range(zone_cards.size() - 1, -1, -1):
		var card_node: Node3D = zone_cards[i]
		var btn := TextureButton.new()
		btn.ignore_texture_size = true
		btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		btn.custom_minimum_size = Vector2(190, 265)

		if zone_title.begins_with("SCRY ") and zone_owner_id == engine.local_player_id:
			btn.tooltip_text = "Click to put on Bottom of Library"
			btn.pressed.connect(func():
				engine.library_stack.erase(card_node)
				engine.zone_manager.move_to_bottom_library(card_node)
				btn.queue_free()
			)
		elif zone_title.begins_with("SURVEIL ") and zone_owner_id == engine.local_player_id:
			btn.tooltip_text = "Click to put into Graveyard"
			btn.pressed.connect(func():
				engine.library_stack.erase(card_node)
				engine._on_card_to_graveyard(card_node)
				btn.queue_free()
			)
		elif "DISCARD" in zone_title.to_upper() and zone_owner_id == engine.local_player_id:
			btn.tooltip_text = "Click to Discard this card"
			btn.pressed.connect(func():
				if not MagicRules.is_land(card_node.card_data):
					var prev_nl: int = int(engine.get_meta("last_discarded_nonland_count")) if engine.has_meta("last_discarded_nonland_count") else 0
					engine.set_meta("last_discarded_nonland_count", prev_nl + 1)
				engine.hand_cards.erase(card_node)
				engine.player_hands.get(engine.local_player_id, []).erase(card_node)
				engine.zone_manager.update_hand_positions(true)
				engine._on_card_to_graveyard(card_node)
				if engine.has_method("check_and_queue_triggers"):
					engine.check_and_queue_triggers("DISCARD", card_node, engine.local_player_id)
				btn.queue_free()
				hud.discard_remaining = maxi(0, hud.discard_remaining - 1)
				if hud.discard_remaining <= 0 or engine.hand_cards.is_empty():
					if hud.search_canvas and is_instance_valid(hud.search_canvas):
						hud.search_canvas.queue_free(); hud.search_canvas = null
					if hud._discard_complete_cb.is_valid():
						var cb_ref := hud._discard_complete_cb
						hud._discard_complete_cb = Callable()
						cb_ref.call(true)
					engine.sync_network_state()
				else:
					title_lbl.text = "CHOOSE %d MORE CARD(S) TO DISCARD" % hud.discard_remaining
			)
		elif on_card_chosen.is_valid():
			btn.tooltip_text = "Click to select this card"
			btn.pressed.connect(func():
				if hud.search_canvas and is_instance_valid(hud.search_canvas):
					hud.search_canvas.queue_free(); hud.search_canvas = null
				on_card_chosen.call(card_node)
			)
		elif zone_title.begins_with("Library"):
			btn.pressed.connect(func(): engine._on_tutor_card_selected(card_node))
		elif "Exile" in zone_title and zone_owner_id == engine.local_player_id and bool(card_node.get("is_on_adventure")):
			btn.tooltip_text = "Click to cast Creature from Adventure (Exile)"
			btn.pressed.connect(func():
				hud.search_canvas.queue_free(); hud.search_canvas = null
				card_node.active_face_index = 0
				engine._cast_card_face(card_node, 0, false)
			)
		elif "Graveyard" in zone_title and zone_owner_id == engine.local_player_id:
			var pa: Dictionary = card_node.parsed_abilities
			var fb_cost := str(pa.get("flashback_cost", ""))
			var esc_cost := str(pa.get("escape_cost", ""))
			var esc_exile := int(pa.get("escape_exile_count", 0))
			var un_cost := str(pa.get("unearth_cost", ""))
			var gy_badge_txt := "FB %s" % fb_cost if not fb_cost.is_empty() else ("ESC %s" % esc_cost if not esc_cost.is_empty() else ("UNR %s" % un_cost if not un_cost.is_empty() else ""))
			if not gy_badge_txt.is_empty():
				var badge_lbl := Label.new()
				badge_lbl.text = gy_badge_txt
				badge_lbl.add_theme_font_size_override("font_size", 11)
				badge_lbl.add_theme_color_override("font_color", Color(0.35, 1.0, 0.85, 1.0))
				badge_lbl.position = Vector2(8, 6)
				btn.add_child(badge_lbl)
			if not fb_cost.is_empty():
				btn.tooltip_text = "Click to Cast with Flashback (%s)" % fb_cost
				btn.pressed.connect(func():
					hud.search_canvas.queue_free(); hud.search_canvas = null
					engine.cast_from_graveyard(card_node, "flashback", fb_cost, 0)
				)
			elif not esc_cost.is_empty():
				btn.tooltip_text = "Click to Escape (%s, Exile %d other cards)" % [esc_cost, esc_exile]
				btn.pressed.connect(func():
					hud.search_canvas.queue_free(); hud.search_canvas = null
					engine.cast_from_graveyard(card_node, "escape", esc_cost, esc_exile)
				)
			elif not un_cost.is_empty():
				btn.tooltip_text = "Click to Unearth (%s)" % un_cost
				btn.pressed.connect(func():
					hud.search_canvas.queue_free(); hud.search_canvas = null
					engine.cast_from_graveyard(card_node, "unearth", un_cost, 0)
				)
			else:
				var kw_c_gy: Dictionary = pa.get("kw_costs", {})
				var gy_mode := ""
				var gy_cost := ""
				for m_k in ["scavenge", "embalm", "eternalize", "encore", "disturb", "harmonize", "mayhem", "beam me up"]:
					var mc := str(kw_c_gy.get(m_k, ""))
					if not mc.is_empty():
						gy_mode = m_k; gy_cost = mc; break
				if gy_mode.is_empty() and MagicRules.has_multiple_faces(card_node.card_data):
					var f1_ol := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", 1)).to_lower()
					if "aftermath" in f1_ol:
						gy_mode = "aftermath"
						gy_cost = str(MagicRules.get_card_attribute(card_node.card_data, "mana_cost", "", 1))
				if gy_mode.is_empty():
					var base_mc := str(MagicRules.get_card_attribute(card_node.card_data, "mana_cost", ""))
					if card_node.has_method("has_keyword") and bool(card_node.has_keyword("jump-start")) and not engine.hand_cards.is_empty():
						gy_mode = "jump-start"; gy_cost = base_mc
					elif card_node.has_method("has_keyword") and bool(card_node.has_keyword("retrace")):
						for hc in engine.hand_cards:
							if is_instance_valid(hc) and MagicRules.is_land(hc.card_data):
								gy_mode = "retrace"; gy_cost = base_mc; break
				if not gy_mode.is_empty():
					var b_lbl := Label.new()
					b_lbl.text = "%s %s" % [gy_mode.to_upper(), gy_cost]
					b_lbl.add_theme_font_size_override("font_size", 11)
					b_lbl.add_theme_color_override("font_color", Color(0.45, 0.95, 0.65, 1.0))
					b_lbl.position = Vector2(8, 6)
					btn.add_child(b_lbl)
					btn.tooltip_text = "Click to %s (%s)" % [gy_mode.capitalize(), gy_cost]
					var gm_cap := gy_mode
					var gc_cap := gy_cost
					btn.pressed.connect(func():
						hud.search_canvas.queue_free(); hud.search_canvas = null
						engine.cast_from_graveyard(card_node, gm_cap, gc_cap, 0)
					)

		grid.add_child(btn)
		card_button_map[card_node] = btn

		var tex: Texture2D = null
		if not bool(card_node.get("in_library")):
			tex = engine._get_card_texture(card_node)
		var front_url: String = str(card_node.card_data.get("image_url", ""))
		if front_url.is_empty() and card_node.card_data.get("card_faces") is Array and not card_node.card_data["card_faces"].is_empty():
			var face: Dictionary = card_node.card_data["card_faces"][0]
			var uris: Dictionary = face.get("image_uris", {})
			front_url = str(uris.get("normal", uris.get("small", "")))
		if tex == null and not front_url.is_empty():
			tex = CardManager.get_cached_image_texture(front_url)
		if tex:
			btn.texture_normal = tex
		else:

			if not front_url.is_empty():
				var btn_id := btn.get_instance_id()
				var card_id := card_node.get_instance_id()
				var http := HTTPRequest.new()
				btn.add_child(http)
				var http_id := http.get_instance_id()
				http.request_completed.connect(func(_res, response_code, _hdr, body):
					var req_ref := instance_from_id(http_id)
					if req_ref and is_instance_valid(req_ref): req_ref.queue_free()
					if response_code == 200:
						var fetched_tex: Texture2D = CardManager.store_image_to_cache(front_url, body)
						if fetched_tex:
							var btn_ref := instance_from_id(btn_id) as TextureButton
							if btn_ref and is_instance_valid(btn_ref):
								btn_ref.texture_normal = fetched_tex
							var c_ref := instance_from_id(card_id) as Node3D
							if c_ref and is_instance_valid(c_ref):
								c_ref.stored_front_texture = fetched_tex
				)
				http.request(front_url, ["User-Agent: MTGBrawlSim/1.0", "Accept: */*"])

	search_input.text_changed.connect(func(query: String):
		var filter_text := query.strip_edges().to_lower()
		for card_node in card_button_map.keys():
			var btn: TextureButton = card_button_map[card_node]
			if filter_text.is_empty():
				btn.visible = true
			else:
				var c_name := str(card_node.card_data.get("name", "")).to_lower()
				var o_text := str(card_node.card_data.get("oracle_text", "")).to_lower()
				var type_line := str(card_node.card_data.get("type_line", "")).to_lower()
				btn.visible = filter_text in c_name or filter_text in o_text or filter_text in type_line
	)

	hud.apply_custom_font(hud.search_canvas)
	search_input.grab_focus()


func open_token_spawner() -> void:
	if hud.token_canvas and hud.token_canvas.is_inside_tree(): return

	hud.token_canvas = CanvasLayer.new()
	hud.token_canvas.layer = 100
	engine.add_child(hud.token_canvas)

	var bg_overlay := ColorRect.new()
	bg_overlay.color = Color(0, 0, 0, 0.75)
	bg_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.token_canvas.add_child(bg_overlay)

	bg_overlay.gui_input.connect(func(event):
		if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed): hud.token_canvas.queue_free(); hud.token_canvas = null
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.token_canvas.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", HUDManager._make_bezier_stylebox(40, 40, 16, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "SPAWN TOKEN"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(1, 0.85, 0.4, 1))
	vbox.add_child(title)

	var search_hbox := HBoxContainer.new()
	search_hbox.add_theme_constant_override("separation", 10)
	vbox.add_child(search_hbox)

	var custom_input := LineEdit.new()
	custom_input.placeholder_text = "Custom Scryfall token (e.g. Squirrel, Eldrazi Scion)..."
	custom_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_input.custom_minimum_size = Vector2(360, 36)
	search_hbox.add_child(custom_input)

	var custom_btn := Button.new()
	custom_btn.text = "SEARCH & SPAWN"
	custom_btn.custom_minimum_size = Vector2(150, 36)
	var spawn_custom = func():
		var q := custom_input.text.strip_edges()
		if q.is_empty(): return
		engine._spawn_new_token({"name": q.capitalize(), "type_line": "Token", "power": "1", "toughness": "1", "query": "name:%s t:token -is:dfc" % q})
		hud.token_canvas.queue_free(); hud.token_canvas = null
	custom_btn.pressed.connect(spawn_custom)
	custom_input.text_submitted.connect(func(_t): spawn_custom.call())
	search_hbox.add_child(custom_btn)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12); grid.add_theme_constant_override("v_separation", 12)
	vbox.add_child(grid)

	for token_data in engine.COMMON_TOKENS:
		var btn := Button.new()
		btn.text = token_data["name"]
		btn.custom_minimum_size = Vector2(140, 46)
		btn.pressed.connect(func(): engine._spawn_new_token(token_data); hud.token_canvas.queue_free(); hud.token_canvas = null)
		grid.add_child(btn)

	hud.apply_custom_font(hud.token_canvas)


func get_legal_sacrifice_candidates(card_node: Node3D, cost_l: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not is_instance_valid(card_node) or not engine:
		return out
	var self_full := str(card_node.card_data.get("name", "")).to_lower().split(" // ")[0].strip_edges()
	var self_short := self_full.split(",")[0].strip_edges() if "," in self_full else self_full
	var has_another := ("another" in cost_l) or ("other " in cost_l)
	var is_self_sac := (not has_another) and ("sacrifice ~" in cost_l or "sacrifice this" in cost_l or (not self_full.is_empty() and ("sacrifice " + self_full) in cost_l) or (self_short.length() >= 3 and ("sacrifice " + self_short) in cost_l))
	if is_self_sac:
		out.append(card_node)
		return out
	var sac_phrase := cost_l
	var sac_pos := cost_l.find("sacrifice ")
	if sac_pos != -1:
		sac_phrase = cost_l.substr(sac_pos + 10)
		for stop_tok in [",", ":", " and "]:
			var sp := sac_phrase.find(stop_tok)
			if sp != -1:
				sac_phrase = sac_phrase.substr(0, sp)
	sac_phrase = sac_phrase.strip_edges().trim_suffix(".")
	var req_nonland := "nonland" in sac_phrase
	var req_nontoken := "nontoken" in sac_phrase
	var req_token := (not req_nontoken) and ("token" in sac_phrase)
	var filter_tokens: Array[String] = []
	for raw_w in sac_phrase.replace("-", " ").split(" "):
		var w := raw_w.strip_edges()
		if w.is_empty() or w in ["a", "an", "the", "another", "other", "any", "one", "two", "three", "nonland", "nontoken", "token", "you", "control", "or", "permanent", "permanents"]:
			continue
		if w.ends_with("s") and not w.ends_with("ss") and w.length() > 3:
			w = w.substr(0, w.length() - 1)
		filter_tokens.append(w)
	for p in engine.battlefield_non_lands + engine.battlefield_lands:
		if not is_instance_valid(p) or not p.is_on_battlefield or engine.get_card_controller_id(p) != engine.local_player_id:
			continue
		if has_another and p == card_node:
			continue
		if req_nonland and MagicRules.is_land(p.card_data):
			continue
		if req_nontoken and bool(p.get("is_token")):
			continue
		if req_token and not bool(p.get("is_token")):
			continue
		var p_tl := MagicRules.get_card_type_line(p.card_data).to_lower()
		if "type_overrides" in p:
			for ov in p.type_overrides:
				p_tl += " " + str(ov).to_lower()
		var p_words: Array[String] = []
		for pw in p_tl.replace("—", " ").replace("-", " ").split(" "):
			var cw := pw.strip_edges()
			if not cw.is_empty():
				p_words.append(cw)
		var ok := true
		for ft in filter_tokens:
			if ft == "creature":
				if not MagicRules.is_creature(p.card_data, 0, p):
					ok = false; break
			elif ft == "land":
				if not MagicRules.is_land(p.card_data):
					ok = false; break
			elif not (ft in p_words):
				ok = false; break
		if ok:
			out.append(p)
	return out


func open_activated_abilities_menu(card_node: Node3D) -> void:
	var existing_act := engine.get_node_or_null("ActivatedAbilitiesUI")
	if existing_act: existing_act.queue_free()
	var abilities: Array = card_node.get_activated_abilities().duplicate()
	if card_node.has_meta("is_commander") and bool(card_node.get_meta("is_commander")) and MagicRules.is_creature(card_node.card_data, 0, card_node):
		var cmd_owner: int = engine.get_card_owner_id(card_node)
		for bg in engine.battlefield_non_lands + engine.battlefield_lands:
			if is_instance_valid(bg) and engine.get_card_owner_id(bg) == cmd_owner and "parsed_abilities" in bg:
				for gca in bg.parsed_abilities.get("granted_commander_abilities", []):
					for g_act in gca.get("activated_abilities", []):
						abilities.append(g_act)
	var loy_abilities: Array = []
	if MagicRules.is_planeswalker(card_node.card_data):
		loy_abilities = card_node.parsed_abilities.get("loyalty_abilities", []).duplicate()
		for p_grant in engine.battlefield_non_lands + engine.battlefield_lands:
			if not is_instance_valid(p_grant) or engine.get_card_owner_id(p_grant) != engine.local_player_id: continue
			var g_ol := str(MagicRules.get_card_attribute(p_grant.card_data, "oracle_text", ""))
			if "planeswalkers you control have" in g_ol.to_lower():
				var g_pa: Dictionary = OracleParser.parse_oracle_text(g_ol)
				var g_list: Array = g_pa.get("granted_loyalty_abilities", [])
				if g_list.is_empty(): g_list = g_pa.get("loyalty_abilities", [])
				for glab in g_list:
					loy_abilities.append(glab)
	var can_transform: bool = MagicRules.is_transform(card_node.card_data)
	var is_room: bool = MagicRules.is_room(card_node.card_data)
	var locked_doors: Array[int] = []
	if is_room:
		for d in [0, 1]:
			if not (d in card_node.unlocked_rooms):
				locked_doors.append(d)

	# Always allow opening menu on battlefield permanents so Counter Manager is accessible

	var popup := CanvasLayer.new()
	popup.name = "ActivatedAbilitiesUI"
	popup.layer = 60
	engine.add_child(popup)

	var bg_overlay := ColorRect.new()
	bg_overlay.color = Color(0, 0, 0, 0.65)
	bg_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	bg_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(bg_overlay)
	bg_overlay.gui_input.connect(func(event):
		if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
			engine.handle_escape_or_backdrop_cancel()
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var vp_sz_a := engine.get_viewport().get_visible_rect().size
	var max_w_a := minf(600.0, vp_sz_a.x - 32.0)
	var max_h_a := minf(560.0, vp_sz_a.y - 48.0)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(400.0, max_w_a), 0.0)
	center.add_child(panel)

	var outer_v := VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 10)
	panel.add_child(outer_v)

	var title := Label.new()
	title.text = "ACTIVATED ABILITIES — %s" % card_node.card_data.get("name", "").to_upper()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(max_w_a - 36.0, 0.0)
	outer_v.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(max_w_a - 24.0, 0.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_v.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vbox)

	if card_node.has_meta("is_manifested") and bool(card_node.get_meta("is_manifested")):
		var real_d: Dictionary = card_node.get_meta("manifested_card_data") if card_node.has_meta("manifested_card_data") else {}
		if not real_d.is_empty() and MagicRules.is_creature(real_d):
			var flip_cost: String = str(real_d.get("mana_cost", ""))
			var flip_btn := Button.new()
			flip_btn.text = "Turn Face Up: %s (%s)" % [str(real_d.get("name", "Creature")), flip_cost if not flip_cost.is_empty() else "{0}"]
			flip_btn.custom_minimum_size = Vector2(360, 40)
			flip_btn.pressed.connect(func():
				if flip_cost.is_empty() or engine.can_pay_and_drain_cost(flip_cost, engine.local_player_id, {}):
					popup.queue_free()
					card_node.remove_meta("is_manifested")
					card_node.remove_meta("manifested_card_data")
					card_node.card_data = real_d
					if card_node.has_method("make_active"): card_node.make_active(real_d)
					if card_node.has_method("refresh_visual_status"): card_node.refresh_visual_status()
					engine.run_state_based_actions()
			)
			vbox.add_child(flip_btn)

	for loy_ab in loy_abilities:
		var d_str: String = str(loy_ab.get("delta_str", "0")).replace("−", "-")
		var eff_raw: String = str(loy_ab.get("effect_raw", ""))
		var btn := Button.new()
		btn.text = "[%s]: %s" % [d_str, eff_raw]
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.custom_minimum_size = Vector2(360, 40)
		var cur_loy: int = card_node.get_named_counter("loyalty") if card_node.has_method("get_named_counter") else 0
		var delta_val: int = 0 if "X" in d_str.to_upper() else d_str.to_int()
		var already_used: bool = bool(card_node.get("loyalty_activated_this_turn"))
		var can_pay_x: bool = not ("X" in d_str.to_upper() and cur_loy <= 0 and d_str.begins_with("-"))
		var can_act: bool = engine.turn_manager.can_act_sorcery_speed(engine.local_player_id) and not already_used and can_pay_x and (delta_val >= 0 or cur_loy >= abs(delta_val))
		btn.disabled = not can_act
		var l_target_req: String = str(loy_ab.get("target_requirement", "")).strip_edges()
		if l_target_req.is_empty() and "target " in eff_raw.to_lower():
			l_target_req = OracleParser.extract_target_requirement(eff_raw)
		btn.pressed.connect(func():
			var req_cnt_l := OracleParser.count_required_targets(eff_raw)
			if req_cnt_l > 0 and not l_target_req.is_empty():
				var avail_l := MagicRules.count_legal_targets(l_target_req, engine.local_player_id, engine, card_node)
				if avail_l < req_cnt_l:
					popup.queue_free()
					hud.show_toast("Not enough legal targets (%d needed, %d available)" % [req_cnt_l, avail_l])
					return
			popup.queue_free()
			var commit_loyalty := func(chosen_tgt: Variant):
				if "X" in d_str.to_upper():
					hud.open_x_stepper_popup(str(card_node.card_data.get("name", "Planeswalker")), "[-X] Loyalty", cur_loy, func(x_val: int):
						card_node.modify_named_counter("loyalty", -x_val)
						card_node.loyalty_activated_this_turn = true
						if engine.has_method("refresh_playable_card_glows"): engine.refresh_playable_card_glows()
						var sub_ab: Dictionary = loy_ab.duplicate()
						sub_ab["effect_raw"] = OracleParser.substitute_x_in_text(eff_raw, x_val)
						engine._push_ability_to_stack(card_node, sub_ab, "Loyalty [-%d]" % x_val, chosen_tgt)
					)
				else:
					card_node.modify_named_counter("loyalty", delta_val)
					card_node.loyalty_activated_this_turn = true
					if engine.has_method("refresh_playable_card_glows"): engine.refresh_playable_card_glows()
					engine._push_ability_to_stack(card_node, loy_ab, "Loyalty [%s]" % d_str, chosen_tgt)
			if not l_target_req.is_empty():
				hud.start_generic_targeting("SELECT %s" % l_target_req.to_upper(), func(tgt): commit_loyalty.call(tgt), l_target_req, card_node, eff_raw)
			else:
				commit_loyalty.call(null)
		)
		vbox.add_child(btn)

	if bool(card_node.get("is_face_down")) and engine.get_card_owner_id(card_node) == engine.local_player_id and engine.turn_manager and engine.turn_manager.holds_priority(engine.local_player_id):
		var fd_pa: Dictionary = card_node.parsed_abilities if "parsed_abilities" in card_node else {}
		var fd_kws: Dictionary = fd_pa.get("kw_costs", {})
		var flip_cost: String = str(fd_kws.get("morph", fd_kws.get("megamorph", fd_kws.get("disguise", ""))))
		if flip_cost.is_empty() and MagicRules.is_creature(card_node.card_data):
			flip_cost = str(card_node.card_data.get("mana_cost", ""))
		if not flip_cost.is_empty():
			var flip_btn := Button.new()
			flip_btn.text = "Turn Face Up (%s)" % flip_cost
			flip_btn.custom_minimum_size = Vector2(360, 40)
			var c_flip_ref := card_node
			flip_btn.pressed.connect(func():
				popup.queue_free()
				if is_instance_valid(c_flip_ref) and engine.can_pay_and_drain_cost(flip_cost, engine.local_player_id, {"is_activated": true}):
					engine.turn_card_face_up(c_flip_ref)
			)
			vbox.add_child(flip_btn)

	var ab_pa_menu: Dictionary = card_node.parsed_abilities if "parsed_abilities" in card_node else {}
	var ab_kw_costs: Dictionary = ab_pa_menu.get("kw_costs", {})
	if ab_kw_costs.has("aura swap") and MagicRules.is_aura(card_node.card_data) and engine.get_card_owner_id(card_node) == engine.local_player_id and engine.turn_manager and engine.turn_manager.holds_priority(engine.local_player_id):
		var as_cost: String = str(ab_kw_costs.get("aura swap", ""))
		var hand_auras: Array[Node3D] = []
		for ha in engine.hand_cards:
			if is_instance_valid(ha) and MagicRules.is_aura(ha.card_data):
				hand_auras.append(ha)
		if not as_cost.is_empty():
			var as_btn := Button.new()
			as_btn.text = "Aura Swap (%s)" % as_cost
			as_btn.custom_minimum_size = Vector2(360, 40)
			as_btn.disabled = hand_auras.is_empty()
			var c_as_ref := card_node
			as_btn.pressed.connect(func():
				popup.queue_free()
				if not is_instance_valid(c_as_ref) or hand_auras.is_empty(): return
				var host_att: Variant = c_as_ref.get("attached_to") if "attached_to" in c_as_ref else null
				var do_swap := func(new_aura: Node3D):
					if not is_instance_valid(c_as_ref) or not is_instance_valid(new_aura): return
					if not engine.can_pay_and_drain_cost(as_cost, engine.local_player_id, {"is_activated": true}): return
					engine.hand_cards.erase(new_aura)
					engine.zone_manager.update_hand_positions(true)
					engine.zone_manager.move_to_hand(c_as_ref)
					if host_att is Node3D and is_instance_valid(host_att):
						engine.zone_manager.attach_card_to_creature(new_aura, host_att as Node3D, false)
					else:
						engine.zone_manager.move_to_battlefield_from_zone(new_aura, engine.local_player_id, false)
					engine.run_state_based_actions()
				if hand_auras.size() == 1:
					do_swap.call(hand_auras[0])
				else:
					var ao: Array[String] = []
					for ha2 in hand_auras: ao.append(str(ha2.card_data.get("name", "Aura")))
					hud.open_choice_popup("AURA SWAP — CHOOSE AURA", ao, func(ai2: int):
						if ai2 >= 0 and ai2 < hand_auras.size(): do_swap.call(hand_auras[ai2])
					)
			)
			vbox.add_child(as_btn)
	if ab_kw_costs.has("transfigure") and MagicRules.is_creature(card_node.card_data, 0, card_node) and engine.get_card_owner_id(card_node) == engine.local_player_id:
		var tf_cost: String = str(ab_kw_costs.get("transfigure", ""))
		if not tf_cost.is_empty():
			var tf_btn := Button.new()
			tf_btn.text = "Transfigure (%s, Sacrifice — Sorcery)" % tf_cost
			tf_btn.custom_minimum_size = Vector2(360, 40)
			tf_btn.disabled = not (engine.turn_manager and engine.turn_manager.can_act_sorcery_speed(engine.local_player_id))
			var c_tf_ref := card_node
			tf_btn.pressed.connect(func():
				popup.queue_free()
				if not is_instance_valid(c_tf_ref) or not engine.can_pay_and_drain_cost(tf_cost, engine.local_player_id, {"is_activated": true}): return
				var tgt_mv: int = int(round(float(c_tf_ref.card_data.get("cmc", 0.0))))
				engine.zone_manager.move_to_graveyard(c_tf_ref)
				var tf_cands: Array[Node3D] = []
				for lc in engine.library_stack:
					if is_instance_valid(lc) and MagicRules.is_creature(lc.card_data) and int(round(float(lc.card_data.get("cmc", 0.0)))) == tgt_mv:
						tf_cands.append(lc)
				if tf_cands.is_empty():
					engine.zone_manager.shuffle_library()
					hud.show_toast("No creature with mana value %d in library" % tgt_mv)
					return
				var put_tf := func(chosen_c: Node3D):
					if is_instance_valid(chosen_c):
						engine.library_stack.erase(chosen_c)
						engine.zone_manager.move_to_battlefield_from_zone(chosen_c, engine.local_player_id, false)
						engine.zone_manager.shuffle_library()
						engine.run_state_based_actions()
				if tf_cands.size() == 1:
					put_tf.call(tf_cands[0])
				else:
					var tfo: Array[String] = []
					for tc in tf_cands: tfo.append(str(tc.card_data.get("name", "Creature")))
					hud.open_choice_popup("TRANSFIGURE (MV %d)" % tgt_mv, tfo, func(tfi: int):
						if tfi >= 0 and tfi < tf_cands.size(): put_tf.call(tf_cands[tfi])
					)
			)
			vbox.add_child(tf_btn)

	if ab_kw_costs.has("level up") and engine.get_card_owner_id(card_node) == engine.local_player_id:
		var lv_cost: String = str(ab_kw_costs.get("level up", ""))
		if not lv_cost.is_empty():
			var lv_btn := Button.new()
			lv_btn.text = "Level Up (%s — Sorcery)" % lv_cost
			lv_btn.custom_minimum_size = Vector2(360, 40)
			lv_btn.disabled = not (engine.turn_manager and engine.turn_manager.can_act_sorcery_speed(engine.local_player_id))
			var c_lv_ref := card_node
			lv_btn.pressed.connect(func():
				popup.queue_free()
				if is_instance_valid(c_lv_ref) and engine.can_pay_and_drain_cost(lv_cost, engine.local_player_id, {"is_activated": true}):
					if c_lv_ref.has_method("modify_named_counter"): c_lv_ref.modify_named_counter("level", 1)
					engine.run_state_based_actions()
			)
			vbox.add_child(lv_btn)
	if card_node.has_meta("hideaway_linked") and card_node.has_meta("linked_exiled_cards") and engine.get_card_owner_id(card_node) == engine.local_player_id and engine.turn_manager and engine.turn_manager.holds_priority(engine.local_player_id):
		var hw_arr: Array = card_node.get_meta("linked_exiled_cards")
		for hw_v in hw_arr:
			if hw_v is Node3D and is_instance_valid(hw_v):
				var hw_c := hw_v as Node3D
				var hw_btn := Button.new()
				hw_btn.text = "Play Hideaway: %s (Free)" % str(hw_c.card_data.get("name", "Card"))
				hw_btn.custom_minimum_size = Vector2(360, 40)
				var c_hw_host := card_node
				hw_btn.pressed.connect(func():
					popup.queue_free()
					if is_instance_valid(hw_c) and is_instance_valid(c_hw_host):
						var cur_hw: Array = c_hw_host.get_meta("linked_exiled_cards") if c_hw_host.has_meta("linked_exiled_cards") else []
						cur_hw.erase(hw_c)
						c_hw_host.set_meta("linked_exiled_cards", cur_hw)
						if hw_c.has_meta("exiled_under_card"): hw_c.remove_meta("exiled_under_card")
						engine.exile_stack.erase(hw_c)
						engine.zone_manager.update_battlefield_positions(true)
						engine.cast_revealed_spell_immediately(hw_c, engine.local_player_id, true)
				)
				vbox.add_child(hw_btn)

	if card_node.has_method("has_keyword") and bool(card_node.has_keyword("hidden agenda")) and not bool(card_node.get_meta("hidden_agenda_revealed", false)) and engine.get_card_owner_id(card_node) == engine.local_player_id:
		var ha_btn := Button.new()
		ha_btn.text = "Hidden Agenda — Name & Reveal"
		ha_btn.custom_minimum_size = Vector2(360, 40)
		var c_ha_ref := card_node
		ha_btn.pressed.connect(func():
			popup.queue_free()
			var c_names: Array[String] = []
			for bc in engine.battlefield_non_lands + engine.hand_cards:
				if is_instance_valid(bc):
					var bn := str(bc.card_data.get("name", ""))
					if not bn.is_empty() and not (bn in c_names): c_names.append(bn)
			if c_names.is_empty(): c_names = ["Commander"]
			hud.open_choice_popup("HIDDEN AGENDA — NAME CARD", c_names.slice(0, 12), func(hi: int):
				if hi >= 0 and hi < c_names.size() and is_instance_valid(c_ha_ref):
					c_ha_ref.set_meta("hidden_agenda_name", c_names[hi])
					c_ha_ref.set_meta("hidden_agenda_revealed", true)
					engine.run_state_based_actions()
			)
		)
		vbox.add_child(ha_btn)

	if ab_kw_costs.has("craft") and MagicRules.is_transform(card_node.card_data) and engine.get_card_owner_id(card_node) == engine.local_player_id:
		var cr_cost: String = str(ab_kw_costs.get("craft", ""))
		var cr_mat: String = str(ab_pa_menu.get("craft_material", "artifact"))
		var cr_cands: Array[Node3D] = []
		for mat_p in engine.battlefield_non_lands + engine.battlefield_lands + engine.graveyard_stack:
			if not is_instance_valid(mat_p) or mat_p == card_node: continue
			if mat_p.is_on_battlefield and engine.get_card_owner_id(mat_p) != engine.local_player_id: continue
			var mat_tl: String = MagicRules.get_card_type_line(mat_p.card_data).to_lower()
			var mat_ok: bool = ("permanent" in cr_mat) or ("artifact" in cr_mat and "artifact" in mat_tl) or ("creature" in cr_mat and "creature" in mat_tl) or ("land" in cr_mat and "land" in mat_tl) or ("enchantment" in cr_mat and "enchantment" in mat_tl)
			if mat_ok: cr_cands.append(mat_p)
		if not cr_cost.is_empty():
			var cr_btn := Button.new()
			cr_btn.text = "Craft with %s (%s — Sorcery)" % [cr_mat.capitalize(), cr_cost]
			cr_btn.custom_minimum_size = Vector2(360, 40)
			cr_btn.disabled = cr_cands.is_empty() or not (engine.turn_manager and engine.turn_manager.can_act_sorcery_speed(engine.local_player_id))
			var c_cr_ref := card_node
			cr_btn.pressed.connect(func():
				popup.queue_free()
				if not is_instance_valid(c_cr_ref) or cr_cands.is_empty(): return
				var do_craft := func(mat_chosen: Node3D):
					if not is_instance_valid(c_cr_ref) or not is_instance_valid(mat_chosen): return
					if not engine.can_pay_and_drain_cost(cr_cost, engine.local_player_id, {"is_activated": true}): return
					engine.zone_manager.move_to_exile(mat_chosen)
					engine.zone_manager.move_to_exile(c_cr_ref)
					c_cr_ref.set_meta("return_transformed", true)
					engine.zone_manager.move_to_battlefield_from_zone(c_cr_ref, engine.local_player_id, false)
					if c_cr_ref.has_method("transform_card"): c_cr_ref.transform_card(1, false)
					engine.run_state_based_actions()
				if cr_cands.size() == 1:
					do_craft.call(cr_cands[0])
				else:
					var cro: Array[String] = []
					for crp in cr_cands: cro.append("Exile %s" % str(crp.card_data.get("name", "Material")))
					hud.open_choice_popup("CRAFT — EXILE %s" % cr_mat.to_upper(), cro, func(cri: int):
						if cri >= 0 and cri < cr_cands.size(): do_craft.call(cr_cands[cri])
					)
			)
			vbox.add_child(cr_btn)

	for ab in abilities:
		var cost_raw: String = ab.get("cost_raw", "")
		if bool(ab.get("is_power_up", false)) and card_node.has_meta("entered_turn") and engine.turn_manager and int(card_node.get_meta("entered_turn")) == int(engine.turn_manager.turn_number):
			cost_raw = ContinuousEffectsEngine.apply_offering_cost_reduction(cost_raw, str(MagicRules.get_card_attribute(card_node.card_data, "mana_cost", "")))
		var effect_raw: String = ab.get("effect_raw", "")
		var target_req: String = str(ab.get("target_requirement", ""))
		var btn := Button.new()
		btn.text = ("Equip %s: %s" % [cost_raw, effect_raw]) if bool(ab.get("is_equip", false)) else (("%s: %s (Sorcery)" % [cost_raw, effect_raw]) if bool(ab.get("is_class_level_up", false)) else ("%s: %s" % [cost_raw, effect_raw]))
		var cost_l_btn := cost_raw.to_lower()
		var needs_discard_cnt := (AbilityResolver._extract_number(cost_l_btn, "discard ") if "discard " in cost_l_btn else 0)
		var needs_tap_enchanted := ("tap enchanted" in cost_l_btn)
		var ench_host: Node3D = card_node.get("attached_to") as Node3D if ("attached_to" in card_node) else null
		var restr_res := MagicRules.can_activate_ability_restrictions(card_node, ab, engine.local_player_id, engine)
		if engine.is_activated_ability_suppressed(card_node):
			btn.disabled = true
			btn.text += " [Abilities Disabled]"
		elif not bool(restr_res.get("allowed", true)):
			btn.disabled = true
			btn.text += " [%s]" % str(restr_res.get("reason", "Restricted"))
		elif needs_tap_enchanted and (ench_host == null or not is_instance_valid(ench_host) or ench_host.is_tapped):
			btn.disabled = true
			btn.text += " [Enchanted Tapped]"
		elif needs_discard_cnt > 0 and engine.hand_cards.size() < needs_discard_cnt:
			btn.disabled = true
			btn.text += " [Need Discard]"
		elif "exiled with" in cost_l_btn:
			var lk_menu: Array = card_node.get_meta("linked_exiled_cards") if card_node.has_meta("linked_exiled_cards") else []
			if lk_menu.is_empty():
				btn.disabled = true
				btn.text += " [No Exiled Card]"
		elif "sacrifice" in cost_l_btn:
			if get_legal_sacrifice_candidates(card_node, cost_l_btn).is_empty():
				btn.disabled = true
				btn.text += " [No Valid Sacrifice]"
		var rem_c_rx := MagicRules.rx("remove\\s+(a|an|one|two|three|four|five|\\d+)\\s+([a-z0-9+/\\-]+)\\s+counter")
		var rem_m := rem_c_rx.search(cost_raw.to_lower())
		var rem_cnt: int = 0
		var rem_type: String = ""
		if rem_m:
			var w_amt := rem_m.get_string(1)
			rem_cnt = w_amt.to_int() if w_amt.is_valid_int() else ({"a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5}.get(w_amt, 1))
			rem_type = rem_m.get_string(2).strip_edges().to_lower()
			var has_c: int = 0
			if rem_type == "+1/+1": has_c = maxi(0, int(card_node.counter_amount))
			elif rem_type == "-1/-1": has_c = maxi(0, -int(card_node.counter_amount))
			elif card_node.has_method("get_named_counter"): has_c = card_node.get_named_counter(rem_type)
			if has_c < rem_cnt:
				btn.disabled = true
				btn.text += " [Need %d %s]" % [rem_cnt, rem_type]
		btn.pressed.connect(func():
			var needs_tap := "{T}" in cost_raw or "{t}" in cost_raw
			if needs_tap and card_node.is_tapped:
				popup.queue_free(); return
			var req_cnt := OracleParser.count_required_targets(effect_raw)
			if req_cnt > 0 and not target_req.is_empty():
				var avail_cnt := MagicRules.count_legal_targets(target_req, engine.local_player_id, engine, card_node)
				if avail_cnt < req_cnt:
					popup.queue_free()
					hud.show_toast("Not enough legal targets (%d needed, %d available)" % [req_cnt, avail_cnt])
					return

			var mana_cost := ""
			for m in engine.MANA_COST_REGEX.search_all(cost_raw):
				var sym: String = m.get_string(1).to_upper()
				if sym != "T" and sym != "Q":
					mana_cost += "{" + sym + "}"
			var ab_red_h := ContinuousEffectsEngine.get_activated_ability_cost_reduction(card_node, engine.local_player_id, engine.battlefield_lands, engine.battlefield_non_lands)
			if ab_red_h > 0:
				mana_cost = ContinuousEffectsEngine.apply_activated_cost_reduction(mana_cost, ab_red_h)

			popup.queue_free()

			var finalize_with_sac = func(chosen_tgt: Variant, sac_perm: Node3D):
				if needs_tap and card_node.is_tapped: return
				if needs_tap_enchanted and (ench_host == null or not is_instance_valid(ench_host) or ench_host.is_tapped): return
				if not mana_cost.is_empty() and not engine.can_pay_and_drain_cost(mana_cost, engine.local_player_id, {"is_activated": true, "exclude_source": card_node if needs_tap else null}): return
				if rem_cnt > 0 and not rem_type.is_empty():
					if rem_type == "+1/+1" and card_node.has_method("modify_counters"): card_node.modify_counters(-rem_cnt)
					elif rem_type == "-1/-1" and card_node.has_method("modify_counters"): card_node.modify_counters(rem_cnt)
					elif card_node.has_method("modify_named_counter"): card_node.modify_named_counter(rem_type, -rem_cnt)
				if needs_tap: card_node.toggle_tap()
				if needs_tap_enchanted and ench_host != null and is_instance_valid(ench_host) and not ench_host.is_tapped:
					ench_host.toggle_tap()
				if "exiled with" in cost_l_btn:
					AbilityResolver._handle_put_linked_exile_to_gy(card_node, engine)
				if sac_perm != null and is_instance_valid(sac_perm):
					engine._on_card_to_graveyard(sac_perm)
				var eff_lower := effect_raw.to_lower()
				if "add " in eff_lower:
					var added_any := false
					for m in engine.MANA_SYMBOL_REGEX.search_all(effect_raw.to_upper()):
						var c: String = m.get_string(1)
						if engine.mana_pool.has(c):
							engine.mana_pool[c] += 1
							engine.spawn_mana_produced_animation(card_node, [c])
							added_any = true
					if not added_any:
						var m_abs := OracleParser.parse_mana_abilities(card_node.card_data, card_node)
						if not m_abs.is_empty():
							var paid_ab: Dictionary = m_abs[0].duplicate(true)
							paid_ab["tap_cost"] = false
							paid_ab["mana_cost"] = ""
							paid_ab["sac_cost"] = false
							var cols0: Array = paid_ab.get("colors", [])
							if cols0.size() <= 1 or not (paid_ab.get("fixed_combo", []) as Array).is_empty() or bool(paid_ab.get("dynamic_each_color", false)):
								engine.add_mana_from_ability(card_node, paid_ab, str(cols0[0]) if not cols0.is_empty() else "")
							else:
								hud.show_mana_ability_popup(card_node, [paid_ab])
					hud.update_mana_ui()
				else:
					if engine and engine.turn_manager:
						var ak := MagicRules.sanitize_meta_key("act_cnt_%d_%s" % [int(engine.turn_manager.turn_number), cost_raw])
						card_node.set_meta(ak, int(card_node.get_meta(ak) if card_node.has_meta(ak) else 0) + 1)
						if bool(ab.get("is_boast", false)):
							card_node.set_meta("boast_used_turn_" + str(int(engine.turn_manager.turn_number)), true)
						if bool(ab.get("is_exhaust", false)):
							card_node.set_meta("exhaust_used_" + MagicRules.sanitize_meta_key(str(ab.get("effect_raw", ""))), true)
						if bool(ab.get("is_power_up", false)):
							card_node.set_meta("power_up_used", true)
					engine._finalize_push_ability_to_stack(card_node, ab, "Activated", chosen_tgt)

			var execute_activation_after_discard = func(chosen_tgt: Variant):
				var cost_l := cost_raw.to_lower()
				if not ("sacrifice" in cost_l):
					finalize_with_sac.call(chosen_tgt, null)
					return
				var sac_cands: Array[Node3D] = get_legal_sacrifice_candidates(card_node, cost_l)
				if sac_cands.is_empty():
					hud.show_toast("No legal permanent to sacrifice!")
					return
				if sac_cands.size() == 1:
					finalize_with_sac.call(chosen_tgt, sac_cands[0])
					return
				var sac_opts: Array[String] = []
				for sc in sac_cands:
					var sl := str(sc.card_data.get("name", "Permanent"))
					if MagicRules.is_creature(sc.card_data, 0, sc):
						sl += " (%d/%d)" % [int(sc.dynamic_power), int(sc.dynamic_toughness)]
					sac_opts.append(sl)
				hud.open_choice_popup("SACRIFICE COST — CHOOSE ONE", sac_opts, func(s_idx: int):
					if s_idx >= 0 and s_idx < sac_cands.size():
						finalize_with_sac.call(chosen_tgt, sac_cands[s_idx])
				)

			var execute_activation = func(chosen_tgt: Variant):
				var cost_l_d := cost_raw.to_lower()
				if "discard " in cost_l_d:
					var d_amt := AbilityResolver._extract_number(cost_l_d, "discard ")
					if engine.hand_cards.size() < d_amt:
						hud.show_toast("Not enough cards in hand to discard!")
						return
					hud.open_discard_choice(d_amt, func(did_disc: bool):
						if did_disc:
							execute_activation_after_discard.call(chosen_tgt)
					)
					return
				execute_activation_after_discard.call(chosen_tgt)

			var run_with_x := func(chosen_tgt):
				if "{X}" in cost_raw.to_upper():
					var max_x: int = engine.get_max_available_x(cost_raw, engine.local_player_id)
					hud.open_x_stepper_popup(str(card_node.card_data.get("name", "Ability")), cost_raw, max_x, func(x_val: int):
						var x_cost := cost_raw.replace("{X}", "{%d}" % x_val).replace("{x}", "{%d}" % x_val)
						var x_eff := OracleParser.substitute_x_in_text(effect_raw, x_val)
						if engine.can_pay_and_drain_cost(x_cost, engine.local_player_id, {"is_activated": true, "exclude_source": card_node if needs_tap else null}):
							if needs_tap: card_node.toggle_tap()
							var x_ab: Dictionary = ab.duplicate(); x_ab["effect_raw"] = x_eff
							engine._push_ability_to_stack(card_node, x_ab, "Activated (X=%d)" % x_val, chosen_tgt)
					)
				else:
					execute_activation.call(chosen_tgt)

			if not target_req.is_empty():
				hud.start_generic_targeting("SELECT %s" % target_req.to_upper(), func(tgt): run_with_x.call(tgt), target_req, card_node)
			else:
				run_with_x.call(null)
		)
		vbox.add_child(btn)

	var crew_n: int = int(card_node.parsed_abilities.get("crew_cost", 0)) if "parsed_abilities" in card_node else 0
	if crew_n > 0:
		var crew_btn := Button.new()
		crew_btn.text = "Crew %d (Animate Vehicle)" % crew_n
		crew_btn.pressed.connect(func():
			popup.queue_free()
			var tot_p := 0
			var tapped_crews: Array[Node3D] = []
			for cr in engine.battlefield_non_lands:
				if is_instance_valid(cr) and cr != card_node and not cr.is_tapped and engine.get_card_owner_id(cr) == engine.local_player_id and MagicRules.is_creature(cr.card_data):
					cr.toggle_tap()
					tapped_crews.append(cr)
					tot_p += maxi(0, int(cr.dynamic_power))
					if tot_p >= crew_n: break
			if tot_p >= crew_n:
				card_node.set_meta("crewed_until_eot", true)
				if "type_overrides" in card_node and not ("Creature" in card_node.type_overrides):
					card_node.type_overrides.append("Creature")
				engine.run_state_based_actions()
			else:
				for cr in tapped_crews:
					if is_instance_valid(cr) and cr.is_tapped: cr.toggle_tap()
		)
		vbox.add_child(crew_btn)

	var kw_c: Dictionary = card_node.parsed_abilities.get("kw_costs", {}) if "parsed_abilities" in card_node else {}
	var outlast_c: String = str(kw_c.get("outlast", ""))
	if not outlast_c.is_empty():
		var out_btn := Button.new()
		out_btn.text = "Outlast (%s, {T}: +1/+1 counter)" % outlast_c
		out_btn.disabled = card_node.is_tapped or card_node.has_summoning_sickness or not engine.turn_manager.can_act_sorcery_speed(engine.local_player_id)
		out_btn.pressed.connect(func():
			popup.queue_free()
			if engine.can_pay_and_drain_cost(outlast_c, engine.local_player_id, {"is_activated": true}):
				card_node.toggle_tap()
				if card_node.has_method("modify_counters"): card_node.modify_counters(1)
		)
		vbox.add_child(out_btn)
	var reconf_c: String = str(kw_c.get("reconfigure", ""))
	if not reconf_c.is_empty():
		var rec_btn := Button.new()
		rec_btn.text = "Reconfigure (%s)" % reconf_c
		rec_btn.disabled = not engine.turn_manager.can_act_sorcery_speed(engine.local_player_id)
		rec_btn.pressed.connect(func():
			popup.queue_free()
			if card_node.get("attached_to") != null:
				if engine.can_pay_and_drain_cost(reconf_c, engine.local_player_id, {"is_activated": true}):
					engine.zone_manager.detach_card(card_node)
			else:
				hud.start_generic_targeting("RECONFIGURE — TARGET CREATURE", func(tgt):
					if tgt is Node3D and is_instance_valid(tgt) and engine.can_pay_and_drain_cost(reconf_c, engine.local_player_id, {"is_activated": true}):
						engine.zone_manager.attach_card_to_creature(card_node, tgt, false)
				, "creature you control", card_node)
		)
		vbox.add_child(rec_btn)
	var fort_c: String = str(kw_c.get("fortify", ""))
	if not fort_c.is_empty():
		var f_btn := Button.new()
		f_btn.text = "Fortify (%s)" % fort_c
		f_btn.disabled = not engine.turn_manager.can_act_sorcery_speed(engine.local_player_id)
		f_btn.pressed.connect(func():
			popup.queue_free()
			hud.start_generic_targeting("FORTIFY — TARGET LAND", func(tgt):
				if tgt is Node3D and is_instance_valid(tgt) and engine.can_pay_and_drain_cost(fort_c, engine.local_player_id, {"is_activated": true}):
					engine.zone_manager.attach_card_to_creature(card_node, tgt, false)
			, "land you control", card_node)
		)
		vbox.add_child(f_btn)
	var kw_n_m: Dictionary = card_node.parsed_abilities.get("kw_numbers", {}) if "parsed_abilities" in card_node else {}
	var adapt_n: int = int(kw_n_m.get("adapt", 0))
	if adapt_n > 0:
		var ad_btn := Button.new()
		ad_btn.text = "Adapt %d" % adapt_n
		ad_btn.pressed.connect(func():
			popup.queue_free()
			if card_node.counter_amount == 0 and card_node.has_method("modify_counters"):
				card_node.modify_counters(adapt_n)
		)
		vbox.add_child(ad_btn)
	var mon_n: int = int(kw_n_m.get("monstrosity", 0))
	if mon_n > 0 and not (card_node.has_meta("is_monstrous") and bool(card_node.get_meta("is_monstrous"))):
		var mn_btn := Button.new()
		mn_btn.text = "Monstrosity %d" % mon_n
		mn_btn.pressed.connect(func():
			popup.queue_free()
			card_node.set_meta("is_monstrous", true)
			if card_node.has_method("modify_counters"): card_node.modify_counters(mon_n)
		)
		vbox.add_child(mn_btn)
	if card_node.has_method("has_keyword") and bool(card_node.has_keyword("station")):
		var st_btn := Button.new()
		st_btn.text = "Station (Tap another creature for charge counters)"
		st_btn.disabled = not engine.turn_manager.can_act_sorcery_speed(engine.local_player_id)
		st_btn.pressed.connect(func():
			popup.queue_free()
			hud.start_generic_targeting("STATION — TAP ANOTHER CREATURE", func(tgt):
				if tgt is Node3D and is_instance_valid(tgt) and tgt != card_node and not tgt.is_tapped and MagicRules.is_creature(tgt.card_data, 0, tgt):
					tgt.toggle_tap()
					var p_add := maxi(0, int(tgt.dynamic_power))
					if p_add > 0 and card_node.has_method("modify_named_counter"):
						card_node.modify_named_counter("charge", p_add)
			, "creature you control", card_node)
		)
		vbox.add_child(st_btn)
	if can_transform:
		var tr_btn := Button.new()
		var next_face: int = 1 - card_node.active_face_index
		var next_name := str(MagicRules.get_face_data(card_node.card_data, next_face).get("name", "Other Side"))
		tr_btn.text = "Transform → %s" % next_name
		tr_btn.pressed.connect(func():
			popup.queue_free()
			card_node.transform_card()
			engine.run_state_based_actions()
		)
		vbox.add_child(tr_btn)

	for door_idx in locked_doors:
		var door_face := MagicRules.get_face_data(card_node.card_data, door_idx)
		var door_name := str(door_face.get("name", "Door %d" % (door_idx + 1)))
		var door_cost := str(door_face.get("mana_cost", ""))
		var door_btn := Button.new()
		door_btn.text = "Unlock Door: %s (%s)" % [door_name, door_cost]
		door_btn.pressed.connect(func():
			if not engine.turn_manager.can_act_sorcery_speed(engine.local_player_id):
				popup.queue_free(); return
			if not door_cost.is_empty() and not engine.can_pay_and_drain_cost(door_cost):
				popup.queue_free(); return
			popup.queue_free()
			card_node.unlocked_rooms.append(door_idx)
			if card_node.has_method("refresh_visual_status"):
				card_node.refresh_visual_status()
			var door_oracle := str(door_face.get("oracle_text", ""))
			AbilityResolver.execute_effect_text(door_oracle, card_node, null, engine)
			if engine.has_method("check_and_queue_triggers"):
				engine.check_and_queue_triggers("UNLOCK_DOOR", card_node)
			engine.run_state_based_actions()
		)
		vbox.add_child(door_btn)





	var first_focus_btn: Button = null
	var est_items_h := 0
	for ch_b in vbox.get_children():
		if ch_b is Button:
			var b_act := ch_b as Button
			b_act.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b_act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_act.custom_minimum_size = Vector2(0.0, maxf(40.0, b_act.custom_minimum_size.y))
			if first_focus_btn == null and not b_act.disabled:
				first_focus_btn = b_act
			est_items_h += 58
		else:
			est_items_h += 32
	scroll.custom_minimum_size = Vector2(max_w_a - 24.0, minf(max_h_a - 110.0, float(maxi(60, est_items_h))))

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(140, 38)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(func(): popup.queue_free())
	outer_v.add_child(close_btn)

	hud.apply_custom_font(popup)
	if first_focus_btn != null:
		first_focus_btn.call_deferred("grab_focus")
	else:
		close_btn.call_deferred("grab_focus")


func open_counter_manager(card_node: Node3D) -> void:
	var existing := engine.get_node_or_null("CounterManagerUI")
	if existing: existing.queue_free()

	var popup := Control.new()
	popup.name = "CounterManagerUI"
	popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	engine.add_child(popup)

	var bg_overlay := ColorRect.new()
	bg_overlay.color = Color(0, 0, 0, 0.7)
	bg_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(bg_overlay)
	bg_overlay.gui_input.connect(func(event):
		if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed): popup.queue_free()
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", HUDManager._make_bezier_stylebox(40, 40, 16, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "COUNTERS — %s" % str(card_node.card_data.get("name", "Card")).to_upper()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	vbox.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12); grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(grid)

	var counter_types := ["+1/+1", "Oil", "Charge", "Time", "Loyalty", "Stun", "Shield", "Lore"]
	for ct in counter_types:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var lbl := Label.new()
		lbl.text = ct
		lbl.custom_minimum_size = Vector2(75, 0)
		row.add_child(lbl)

		var val_lbl := Label.new()
		val_lbl.custom_minimum_size = Vector2(30, 0)
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		val_lbl.text = str(int(card_node.counter_amount) if ct == "+1/+1" else int(card_node.get_named_counter(ct)))

		var minus_btn := Button.new()
		minus_btn.text = "-"
		minus_btn.custom_minimum_size = Vector2(28, 28)
		minus_btn.pressed.connect(func():
			if ct == "+1/+1": card_node.modify_counters(-1)
			else: card_node.modify_named_counter(ct, -1)
			val_lbl.text = str(card_node.counter_amount if ct == "+1/+1" else card_node.get_named_counter(ct))
			engine.run_state_based_actions()
		)
		row.add_child(minus_btn)
		row.add_child(val_lbl)

		var plus_btn := Button.new()
		plus_btn.text = "+"
		plus_btn.custom_minimum_size = Vector2(28, 28)
		plus_btn.pressed.connect(func():
			if ct == "+1/+1": card_node.modify_counters(1)
			else: card_node.modify_named_counter(ct, 1)
			val_lbl.text = str(card_node.counter_amount if ct == "+1/+1" else card_node.get_named_counter(ct))
			engine.run_state_based_actions()
		)
		row.add_child(plus_btn)
		grid.add_child(row)

	var close_btn := Button.new()
	close_btn.text = "Done"
	close_btn.pressed.connect(func(): popup.queue_free())
	vbox.add_child(close_btn)

	hud.apply_custom_font(popup)



func open_commander_damage_matrix() -> void:
	var existing := engine.get_node_or_null("CmdDmgMatrixUI")
	if existing: existing.queue_free(); return
	var canvas := CanvasLayer.new()
	canvas.name = "CmdDmgMatrixUI"
	canvas.layer = 110
	engine.add_child(canvas)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.gui_input.connect(func(ev):
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed): canvas.queue_free()
	)
	canvas.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", HUDManager._make_bezier_stylebox(40, 40, 16, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)
	var tl := Label.new()
	tl.text = "COMMANDER DAMAGE MATRIX (21 = Lethal)"
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.add_theme_font_size_override("font_size", 16)
	tl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	hdr.add_child(tl)
	var cb := Button.new()
	cb.text = "✕"
	cb.custom_minimum_size = Vector2(32, 32)
	cb.pressed.connect(func(): canvas.queue_free())
	hdr.add_child(cb)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(grid)

	var corner := Label.new(); corner.text = "Attacker \\ Victim"; corner.custom_minimum_size = Vector2(120, 28)
	grid.add_child(corner)
	for v_pid in [1, 2, 3, 4]:
		var vl := Label.new()
		vl.text = "P%d (%s)" % [v_pid, engine.get_player_display_name(v_pid).left(8)]
		vl.custom_minimum_size = Vector2(90, 28)
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vl.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0))
		grid.add_child(vl)

	for a_pid in [1, 2, 3, 4]:
		var al := Label.new()
		al.text = "P%d Cmdr" % a_pid
		al.custom_minimum_size = Vector2(120, 28)
		al.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
		grid.add_child(al)
		for v_pid in [1, 2, 3, 4]:
			var max_d := 0
			var v_map: Dictionary = engine.commander_damage.get(v_pid, {})
			for k in v_map.keys():
				if k is Node3D and is_instance_valid(k) and engine.get_card_owner_id(k) == a_pid:
					max_d = maxi(max_d, int(v_map[k]))
			var dl := Label.new()
			dl.text = "—" if a_pid == v_pid else str(max_d)
			dl.custom_minimum_size = Vector2(90, 28)
			dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			if max_d >= 21: dl.add_theme_color_override("font_color", Color(1.0, 0.25, 0.25))
			elif max_d >= 15: dl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.25))
			grid.add_child(dl)

	hud.apply_custom_font(canvas)


func open_card_zoom_popup(card_node: Node3D) -> void:
	if not is_instance_valid(card_node): return
	var existing := engine.get_node_or_null("CardZoomUI")
	if existing: existing.queue_free()
	var canvas := CanvasLayer.new()
	canvas.name = "CardZoomUI"
	canvas.layer = 115
	engine.add_child(canvas)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.78)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.gui_input.connect(func(ev):
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed): canvas.queue_free()
	)
	canvas.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", HUDManager._make_bezier_stylebox(40, 40, 16, 16))
	center.add_child(panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 18)
	panel.add_child(hbox)

	var img_rect := TextureRect.new()
	img_rect.custom_minimum_size = Vector2(260, 364)
	img_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if "stored_front_texture" in card_node and card_node.stored_front_texture != null:
		img_rect.texture = card_node.stored_front_texture
	hbox.add_child(img_rect)

	var info_v := VBoxContainer.new()
	info_v.custom_minimum_size = Vector2(320, 0)
	info_v.add_theme_constant_override("separation", 8)
	hbox.add_child(info_v)

	var face_idx: int = int(card_node.get("active_face_index")) if "active_face_index" in card_node else 0
	var cname := str(MagicRules.get_card_attribute(card_node.card_data, "name", "Card", face_idx))
	var mcost := str(MagicRules.get_card_attribute(card_node.card_data, "mana_cost", "", face_idx))
	var tl := MagicRules.get_card_type_line(card_node.card_data, face_idx)
	var oracle := str(MagicRules.get_card_attribute(card_node.card_data, "oracle_text", "", face_idx))

	var title_l := Label.new()
	title_l.text = "%s  %s" % [cname, mcost]
	title_l.add_theme_font_size_override("font_size", 18)
	title_l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	info_v.add_child(title_l)

	var type_l := Label.new()
	type_l.text = tl
	type_l.add_theme_font_size_override("font_size", 13)
	type_l.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
	info_v.add_child(type_l)

	if MagicRules.is_creature(card_node.card_data, face_idx, card_node):
		var pt_l := Label.new()
		pt_l.text = "P/T: %d / %d (Marked Damage: %d)" % [int(card_node.dynamic_power), int(card_node.dynamic_toughness), int(card_node.get("marked_damage"))]
		pt_l.add_theme_font_size_override("font_size", 13)
		info_v.add_child(pt_l)

	info_v.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(320, 220)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_v.add_child(scroll)
	var or_l := Label.new()
	or_l.text = oracle if not oracle.is_empty() else "(No rules text)"
	or_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	or_l.custom_minimum_size = Vector2(305, 0)
	or_l.add_theme_font_size_override("font_size", 13)
	scroll.add_child(or_l)

	var close_b := Button.new()
	close_b.text = "Close"
	close_b.custom_minimum_size = Vector2(120, 36)
	close_b.pressed.connect(func(): canvas.queue_free())
	info_v.add_child(close_b)

	hud.apply_custom_font(canvas)

