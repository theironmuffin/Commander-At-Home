class_name HUDMatchDialogs
extends RefCounted

var hud: HUDManager = null
var engine: Node = null

func setup(p_hud: HUDManager) -> void:
	hud = p_hud
	engine = p_hud.engine

func show_mana_ability_popup(card_node: Node3D, abilities: Array[Dictionary]) -> void:
	var popup := CanvasLayer.new()
	popup.layer = 100
	popup.add_to_group("dismissible_popup")
	engine.add_child(popup)

	var bg_overlay := ColorRect.new()
	bg_overlay.color = Color(0, 0, 0, 0.55)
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

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", HUDManager._make_bezier_stylebox(40, 40, 16, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var c_name: String = str(card_node.card_data.get("name", "Mana Source")) if is_instance_valid(card_node) else "Mana Source"
	var title := Label.new()
	title.text = "TAP %s FOR MANA" % c_name.to_upper()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45, 1.0))
	vbox.add_child(title)

	var card_id := card_node.get_instance_id() if is_instance_valid(card_node) else 0

	var card_owner_id: int = engine.get_card_owner_id(card_node) if is_instance_valid(card_node) and engine.has_method("get_card_owner_id") else engine.local_player_id
	for ab in abilities:
		var colors: Array = (ab.get("colors", []) as Array).duplicate()
		if bool(ab.get("commander_identity", false)) and engine.has_method("get_commander_color_identity"):
			var cmd_ci: Array = engine.get_commander_color_identity(card_owner_id)
			var filtered_ci: Array = []
			for col_v in colors:
				if str(col_v) in cmd_ci: filtered_ci.append(col_v)
			colors = filtered_ci if not filtered_ci.is_empty() else ["C"]
		var fixed_combo: Array = ab.get("fixed_combo", [])
		var mana_cost: String = str(ab.get("mana_cost", ""))
		var life_cost: int = int(ab.get("life_cost", 0))
		var sac_cost: bool = bool(ab.get("sac_cost", false))
		var rest_text: String = str(ab.get("restriction_text", ""))
		var amt: int = int(ab.get("amount", 1))
		var can_afford_mana: bool = true
		if not mana_cost.is_empty() and engine.has_method("_solve_mana_payment"):
			var pay_chk_ctx: Dictionary = {"is_activated": true}
			if bool(ab.get("tap_cost", true)) and is_instance_valid(card_node):
				pay_chk_ctx["exclude_source"] = card_node
			can_afford_mana = bool(engine._solve_mana_payment(mana_cost, card_owner_id, pay_chk_ctx).get("can_pay", false))

		var cost_tags: Array[String] = []
		if not mana_cost.is_empty(): cost_tags.append(mana_cost)
		if life_cost > 0: cost_tags.append("Pay %d life" % life_cost)
		if sac_cost: cost_tags.append("Sacrifice")
		if not rest_text.is_empty(): cost_tags.append(rest_text)
		var note_str := (" [" + ", ".join(cost_tags) + "]") if not cost_tags.is_empty() else ""

		if not fixed_combo.is_empty() or colors.size() <= 1:
			var btn := Button.new()
			var sym_str := ""
			if not fixed_combo.is_empty():
				for fc in fixed_combo: sym_str += "{" + str(fc) + "}"
			else:
				var c0: String = str(colors[0]) if not colors.is_empty() else "C"
				sym_str = ("%dx {%s}" % [amt, c0]) if amt > 1 else ("{" + c0 + "}")
				if engine.MANA_ICONS.has(c0):
					var tex: Texture2D = load(engine.MANA_ICONS[c0])
					if tex: btn.icon = tex; btn.expand_icon = true
			btn.text = "Add %s%s" % [sym_str, note_str]
			btn.custom_minimum_size = Vector2(300, 42)
			var ab_cap := ab.duplicate(true)
			btn.pressed.connect(func():
				var c_ref := instance_from_id(card_id) as Node3D if card_id != 0 else null
				popup.queue_free()
				if c_ref and is_instance_valid(c_ref):
					if bool(ab_cap.get("sac_cost", false)):
						var sac_cands := hud.get_legal_sacrifice_candidates(c_ref, str(ab_cap.get("cost_raw", "sacrifice")).to_lower())
						if sac_cands.is_empty():
							hud.show_toast("No legal permanent to sacrifice!")
							return
						var paid_mana_ab := ab_cap.duplicate(true)
						paid_mana_ab["sac_cost"] = false
						if sac_cands.size() == 1:
							engine._on_card_to_graveyard(sac_cands[0])
							engine.add_mana_from_ability(c_ref, paid_mana_ab, "")
						else:
							var sac_opts: Array[String] = []
							for sc in sac_cands:
								var sl := str(sc.card_data.get("name", "Permanent"))
								if MagicRules.is_creature(sc.card_data, 0, sc):
									sl += " (%d/%d)" % [int(sc.dynamic_power), int(sc.dynamic_toughness)]
								sac_opts.append(sl)
							hud.open_choice_popup("SACRIFICE COST — CHOOSE ONE", sac_opts, func(s_idx: int):
								if s_idx >= 0 and s_idx < sac_cands.size() and is_instance_valid(c_ref) and is_instance_valid(sac_cands[s_idx]):
									engine._on_card_to_graveyard(sac_cands[s_idx])
									engine.add_mana_from_ability(c_ref, paid_mana_ab, "")
							)
					else:
						engine.add_mana_from_ability(c_ref, ab_cap, "")
			)
			vbox.add_child(btn)
		else:
			var sep := HSeparator.new()
			vbox.add_child(sep)
			var hdr_parts: Array[String] = []
			if not mana_cost.is_empty(): hdr_parts.append("Pay " + mana_cost)
			if bool(ab.get("tap_cost", true)): hdr_parts.append("{T}")
			if life_cost > 0: hdr_parts.append("Pay %d life" % life_cost)
			if sac_cost: hdr_parts.append("Sacrifice")
			var hdr_str := (", ".join(hdr_parts) + " — ") if not hdr_parts.is_empty() else ""
			hdr_str += "Choose %d mana:" % amt if amt > 1 else "Choose a color to add:"
			if not rest_text.is_empty(): hdr_str += " (" + rest_text + ")"
			if not can_afford_mana: hdr_str += "  [Need %s]" % mana_cost
			var note_lbl := Label.new()
			note_lbl.text = hdr_str
			note_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			note_lbl.add_theme_font_size_override("font_size", 13)
			note_lbl.add_theme_color_override("font_color", Color(0.95, 0.45, 0.35, 1.0) if not can_afford_mana else Color(0.92, 0.88, 0.72, 1.0))
			vbox.add_child(note_lbl)
			var row := HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", 10)
			vbox.add_child(row)
			for col in colors:
				var c_str := str(col)
				var btn := Button.new()
				btn.custom_minimum_size = Vector2(56, 48)
				btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
				btn.disabled = not can_afford_mana
				var pill := StyleBoxFlat.new()
				pill.bg_color = Color(0.11, 0.14, 0.22, 0.92) if can_afford_mana else Color(0.08, 0.09, 0.13, 0.55)
				pill.border_color = Color(0.38, 0.48, 0.68, 0.85) if can_afford_mana else Color(0.25, 0.25, 0.30, 0.45)
				pill.set_border_width_all(1)
				pill.set_corner_radius_all(8)
				pill.content_margin_left = 8; pill.content_margin_right = 8
				pill.content_margin_top = 6; pill.content_margin_bottom = 6
				btn.add_theme_stylebox_override("normal", pill)
				var pill_h := pill.duplicate() as StyleBoxFlat
				pill_h.bg_color = Color(0.18, 0.24, 0.36, 0.98)
				pill_h.border_color = Color(0.95, 0.80, 0.40, 0.95)
				btn.add_theme_stylebox_override("hover", pill_h)
				if engine.MANA_ICONS.has(c_str):
					var tex: Texture2D = load(engine.MANA_ICONS[c_str])
					if tex: btn.icon = tex; btn.expand_icon = true
				if btn.icon == null: btn.text = "{" + c_str + "}"
				var ab_cap := ab.duplicate(true)
				btn.pressed.connect(func():
					var c_ref := instance_from_id(card_id) as Node3D if card_id != 0 else null
					popup.queue_free()
					if c_ref and is_instance_valid(c_ref):
						if bool(ab_cap.get("sac_cost", false)):
							var sac_cands := hud.get_legal_sacrifice_candidates(c_ref, str(ab_cap.get("cost_raw", "sacrifice")).to_lower())
							if sac_cands.is_empty():
								hud.show_toast("No legal permanent to sacrifice!")
								return
							var paid_mana_ab2 := ab_cap.duplicate(true)
							paid_mana_ab2["sac_cost"] = false
							if sac_cands.size() == 1:
								engine._on_card_to_graveyard(sac_cands[0])
								engine.add_mana_from_ability(c_ref, paid_mana_ab2, c_str)
							else:
								var sac_opts: Array[String] = []
								for sc in sac_cands:
									var sl := str(sc.card_data.get("name", "Permanent"))
									if MagicRules.is_creature(sc.card_data, 0, sc):
										sl += " (%d/%d)" % [int(sc.dynamic_power), int(sc.dynamic_toughness)]
									sac_opts.append(sl)
								hud.open_choice_popup("SACRIFICE COST — CHOOSE ONE", sac_opts, func(s_idx: int):
									if s_idx >= 0 and s_idx < sac_cands.size() and is_instance_valid(c_ref) and is_instance_valid(sac_cands[s_idx]):
										engine._on_card_to_graveyard(sac_cands[s_idx])
										engine.add_mana_from_ability(c_ref, paid_mana_ab2, c_str)
								)
						else:
							engine.add_mana_from_ability(c_ref, ab_cap, c_str)
				)
				row.add_child(btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "Close"
	cancel_btn.custom_minimum_size = Vector2(140, 38)
	cancel_btn.pressed.connect(func(): popup.queue_free())
	vbox.add_child(cancel_btn)

	hud.apply_custom_font(popup)


func toggle_match_log() -> void:
	if hud.match_log_canvas and is_instance_valid(hud.match_log_canvas):
		hud.match_log_canvas.queue_free()
		hud.match_log_canvas = null
		return
	hud.match_log_canvas = CanvasLayer.new()
	hud.match_log_canvas.name = "MatchLogUI"
	hud.match_log_canvas.layer = 115
	engine.add_child(hud.match_log_canvas)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.58)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.gui_input.connect(func(ev):
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
			toggle_match_log()
	)
	hud.match_log_canvas.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.match_log_canvas.add_child(center)

	var vp_sz := engine.get_viewport().get_visible_rect().size
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(780.0, vp_sz.x - 28.0), minf(540.0, vp_sz.y - 36.0))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "MATCH EVENT LOG"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.50, 1.0))
	hdr.add_child(title)

	var close_b := Button.new()
	close_b.text = "Close"
	close_b.custom_minimum_size = Vector2(90, 36)
	close_b.pressed.connect(func(): toggle_match_log())
	hdr.add_child(close_b)

	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 6)
	vbox.add_child(filter_row)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var log_rtl := RichTextLabel.new()
	log_rtl.bbcode_enabled = true
	log_rtl.fit_content = true
	log_rtl.scroll_active = false
	log_rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_rtl.add_theme_font_size_override("normal_font_size", 14)
	log_rtl.add_theme_font_size_override("bold_font_size", 14)
	scroll.add_child(log_rtl)

	var phase_names := {
		TurnManager.TurnPhase.UNTAP: "Untap",
		TurnManager.TurnPhase.UPKEEP: "Upkeep",
		TurnManager.TurnPhase.DRAW_STEP: "Draw",
		TurnManager.TurnPhase.PRECOMBAT_MAIN: "Main 1",
		TurnManager.TurnPhase.COMBAT_BEGIN: "Begin Combat",
		TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS: "Declare Attackers",
		TurnManager.TurnPhase.COMBAT_DECLARE_BLOCKERS: "Declare Blockers",
		TurnManager.TurnPhase.COMBAT_DAMAGE: "Combat Damage",
		TurnManager.TurnPhase.COMBAT_END: "End Combat",
		TurnManager.TurnPhase.POSTCOMBAT_MAIN: "Main 2",
		TurnManager.TurnPhase.END: "End Step",
		TurnManager.TurnPhase.CLEANUP: "Cleanup"
	}

	var _render_log := func(cat: String):
		var lines: Array[String] = []
		if engine.event_ledger and "event_history" in engine.event_ledger:
			var hist: Array = engine.event_ledger.event_history
			var last_header_idx := -1
			for idx in range(hist.size() - 1, -1, -1):
				var ev: Variant = hist[idx]
				if not (ev is Dictionary):
					lines.append(str(ev))
					continue
				var ev_type: int = int(ev.get("type", ev.get("event_type", -1)))
				var d: Dictionary = {}
				if ev.get("payload") is Dictionary: d = ev["payload"]
				elif ev.get("details") is Dictionary: d = ev["details"]
				elif ev.get("data") is Dictionary: d = ev["data"]
				else: d = ev

				match ev_type:
					GameEventLedger.EventType.MANA_EMPTIED, GameEventLedger.EventType.PRIORITY_PASSED:
						continue
					GameEventLedger.EventType.PHASE_CHANGED:
						var t_num := int(d.get("turn_number", d.get("turn", 1)))
						var a_pid := int(d.get("active_player_id", d.get("active_player", 1)))
						var ph_id := int(d.get("new_phase", d.get("phase", 0)))
						var ph_str: String = str(phase_names.get(ph_id, "Phase %d" % ph_id))
						var hdr_txt := "[color=#f5cf6e][b]── Turn %d · %s (P%d %s) ──[/b][/color]" % [t_num, ph_str, a_pid, engine.get_player_display_name(a_pid)]
						if last_header_idx == lines.size() - 1 and last_header_idx >= 0:
							lines[last_header_idx] = hdr_txt
						else:
							lines.append(hdr_txt)
							last_header_idx = lines.size() - 1
					GameEventLedger.EventType.STACK_PUSHED:
						if cat in ["all", "spells"]:
							var ev_nm := str(d.get("card_name", "Ability"))
							var ev_kind := str(d.get("kind", "ability" if ("[" in ev_nm and "]" in ev_nm) else "spell"))
							var ev_pid := int(d.get("player_id", -1))
							var who_str := ("P%d (%s) " % [ev_pid, engine.get_player_display_name(ev_pid)]) if ev_pid > 0 else ""
							var tgt_d := str(d.get("target_desc", "")).strip_edges()
							var tgt_str := (" [color=#f5cf6e]→ Target: %s[/color]" % tgt_d) if not tgt_d.is_empty() else ""
							var eff_d := str(d.get("effect_text", "")).strip_edges()
							if ev_kind == "ability":
								lines.append("  [color=#c792ea]⚡ Ability:[/color] %s%s%s" % [who_str, ev_nm, tgt_str])
								if not eff_d.is_empty():
									lines.append("      [color=#9fb0c7]%s[/color]" % eff_d)
							else:
								lines.append("  [color=#66d4ff]▲ Cast:[/color] %s%s%s" % [who_str, ev_nm, tgt_str])
					GameEventLedger.EventType.STACK_RESOLVED:
						if cat in ["all", "spells"]:
							var r_nm := str(d.get("card_name", "Ability"))
							var r_kind := str(d.get("kind", "ability" if ("[" in r_nm and "]" in r_nm) else "spell"))
							var r_pid := int(d.get("player_id", -1))
							var r_who := ("P%d (%s) — " % [r_pid, engine.get_player_display_name(r_pid)]) if r_pid > 0 else ""
							var r_tgt := str(d.get("target_desc", "")).strip_edges()
							var r_tgt_s := (" [color=#f5cf6e]→ Target: %s[/color]" % r_tgt) if not r_tgt.is_empty() else ""
							var r_eff := str(d.get("effect_text", "")).strip_edges()
							if r_kind == "ability":
								lines.append("  [color=#7ae582]✓ Ability Resolved:[/color] %s%s%s" % [r_who, r_nm, r_tgt_s])
								if not r_eff.is_empty():
									lines.append("      [color=#9fb0c7]%s[/color]" % r_eff)
							else:
								lines.append("  [color=#7ae582]✓ Resolved:[/color] %s%s%s" % [r_who, r_nm, r_tgt_s])
					GameEventLedger.EventType.LIFE_CHANGED:
						if cat in ["all", "life"]:
							var l_pid := int(d.get("player_id", 1))
							var delta := int(d.get("delta", 0))
							var new_l := int(d.get("new_life", 0))
							if delta == 0: continue
							var verb := "gained" if delta > 0 else "lost"
							var col := "#6ee787" if delta > 0 else "#ff6b6b"
							lines.append("  [color=%s]♥ P%d (%s) %s %d life → %d[/color]" % [col, l_pid, engine.get_player_display_name(l_pid), verb, absi(delta), new_l])
					GameEventLedger.EventType.CARD_MOVED:
						if cat in ["all", "moves"]:
							var m_pid := int(d.get("player_id", 1))
							var f_z := str(d.get("from_zone", ""))
							var t_z := str(d.get("to_zone", ""))
							var c_nm := str(d.get("card_name", "a card"))
							if f_z == "Library" and t_z == "Hand":
								if m_pid == engine.local_player_id:
									lines.append("  [color=#c8d6e5]• You drew %s[/color]" % c_nm)
								else:
									lines.append("  [color=#9aa8b8]• P%d (%s) drew a card[/color]" % [m_pid, engine.get_player_display_name(m_pid)])
							else:
								lines.append("  [color=#b8c6d8]• P%d (%s): %s (%s → %s)[/color]" % [m_pid, engine.get_player_display_name(m_pid), c_nm, f_z, t_z])
					GameEventLedger.EventType.CARD_TAPPED:
						if cat in ["all", "moves"]:
							lines.append("  [color=#a0aab8]↷ Tapped %s[/color]" % str(d.get("card_name", "Permanent")))
					GameEventLedger.EventType.CARD_UNTAPPED:
						if cat in ["all", "moves"] and d.has("target_player_id"):
							var u_pid := int(d.get("target_player_id", 1))
							lines.append("  [color=#a0aab8]↺ P%d (%s) untapped all permanents[/color]" % [u_pid, engine.get_player_display_name(u_pid)])
					GameEventLedger.EventType.MANA_ADDED:
						if cat in ["all", "spells"]:
							lines.append("  [color=#ffd166]✦ Added {%s} mana[/color]" % str(d.get("color", "C")))
		log_rtl.text = "
".join(lines) if not lines.is_empty() else "[color=#9aa8b8]No matching events recorded yet.[/color]"

	for f_cfg in [["All", "all"], ["Spells & Triggers", "spells"], ["Life", "life"], ["Draws & Moves", "moves"]]:
		var fb := Button.new()
		fb.text = f_cfg[0]
		fb.custom_minimum_size = Vector2(0, 32)
		var f_key: String = f_cfg[1]
		fb.pressed.connect(func(): _render_log.call(f_key))
		filter_row.add_child(fb)

	_render_log.call("all")
	hud.apply_custom_font(hud.match_log_canvas)
	close_b.grab_focus()


func open_audio_settings_dialog() -> void:
	if not engine: return
	var existing := engine.get_node_or_null("AudioSettingsUI")
	if existing and is_instance_valid(existing):
		existing.queue_free()

	var ac := CanvasLayer.new()
	ac.name = "AudioSettingsUI"
	ac.layer = 120
	engine.add_child(ac)

	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.0, 0.75)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
			if is_instance_valid(ac): ac.queue_free()
	)
	ac.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ac.add_child(center)

	var vp_sz := engine.get_viewport().get_visible_rect().size
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(440.0, vp_sz.x - 24.0), minf(360.0, vp_sz.y - 32.0))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "AUDIO & VOLUME SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(0.98, 0.84, 0.44, 1.0))
	vbox.add_child(title)

	var mute_btn := Button.new()
	var is_muted: bool = engine.sound_manager != null and bool(engine.sound_manager._muted)
	mute_btn.text = "Audio: MUTED (Click to Unmute)" if is_muted else "Audio: ON (Click to Mute)"
	mute_btn.custom_minimum_size = Vector2(0, 38)
	mute_btn.pressed.connect(func():
		if engine.sound_manager:
			var next_m := not bool(engine.sound_manager._muted)
			engine.sound_manager.set_muted(next_m)
			mute_btn.text = "Audio: MUTED (Click to Unmute)" if next_m else "Audio: ON (Click to Mute)"
	)
	vbox.add_child(mute_btn)

	var slider_defs := [
		["Master Vol", float(engine.sound_manager.master_volume) if engine.sound_manager else 0.85, func(v: float): if engine.sound_manager: engine.sound_manager.set_master_volume(v)],
		["SFX Vol", float(engine.sound_manager.sfx_volume) if engine.sound_manager else 0.85, func(v: float): if engine.sound_manager: engine.sound_manager.set_sfx_volume(v)],
		["Music Vol", float(engine.sound_manager.music_volume) if engine.sound_manager else 0.75, func(v: float): if engine.sound_manager: engine.sound_manager.set_music_volume(v)],
	]
	for sd in slider_defs:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var lbl := Label.new()
		lbl.text = str(sd[0])
		lbl.custom_minimum_size = Vector2(90, 0)
		row.add_child(lbl)
		var sl := HSlider.new()
		sl.min_value = 0.0; sl.max_value = 1.0; sl.step = 0.05
		sl.value = float(sd[1])
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cb: Callable = sd[2]
		sl.value_changed.connect(cb)
		row.add_child(sl)
		vbox.add_child(row)

	var ad_row_g := HBoxContainer.new()
	ad_row_g.add_theme_constant_override("separation", 10)
	var ad_lbl_g := Label.new()
	ad_lbl_g.text = "Action Delay"
	ad_lbl_g.custom_minimum_size = Vector2(96, 0)
	ad_row_g.add_child(ad_lbl_g)
	var ad_init_g: float = float(engine.action_delay_seconds) if (engine and "action_delay_seconds" in engine) else 1.0
	var ad_sl_g := HSlider.new()
	ad_sl_g.min_value = 0.5; ad_sl_g.max_value = 5.0; ad_sl_g.step = 0.25
	ad_sl_g.value = ad_init_g
	ad_sl_g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ad_row_g.add_child(ad_sl_g)
	var ad_val_g := Label.new()
	ad_val_g.text = "%.2fs" % ad_init_g
	ad_val_g.custom_minimum_size = Vector2(48, 0)
	ad_val_g.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ad_row_g.add_child(ad_val_g)
	ad_sl_g.value_changed.connect(func(v: float):
		ad_val_g.text = "%.2fs" % v
		if engine and engine.has_method("set_action_delay_seconds"): engine.set_action_delay_seconds(v)
	)
	vbox.add_child(ad_row_g)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	var mode_lbl := Label.new()
	mode_lbl.text = "Music Mode"
	mode_lbl.custom_minimum_size = Vector2(96, 0)
	mode_row.add_child(mode_lbl)
	var mode_opt := OptionButton.new()
	mode_opt.add_item("Random Playlist", 0)
	mode_opt.set_item_metadata(0, "random")
	mode_opt.add_item("Repeat One Song", 1)
	mode_opt.set_item_metadata(1, "repeat_one")
	mode_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_opt.custom_minimum_size = Vector2(0, 34)
	var cur_mode: String = str(engine.sound_manager.music_mode) if (engine.sound_manager and "music_mode" in engine.sound_manager) else "random"
	mode_opt.selected = 1 if cur_mode == "repeat_one" else 0
	mode_row.add_child(mode_opt)
	vbox.add_child(mode_row)

	var track_row := HBoxContainer.new()
	track_row.add_theme_constant_override("separation", 10)
	var track_lbl := Label.new()
	track_lbl.text = "Repeat Song"
	track_lbl.custom_minimum_size = Vector2(96, 0)
	track_row.add_child(track_lbl)
	var track_opt := OptionButton.new()
	track_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track_opt.custom_minimum_size = Vector2(0, 34)
	var tracks: Array[String] = engine.sound_manager.get_music_tracks() if (engine.sound_manager and engine.sound_manager.has_method("get_music_tracks")) else SoundManager.GAME_MUSIC_TRACKS
	var cur_track: String = str(engine.sound_manager.selected_music_track) if (engine.sound_manager and "selected_music_track" in engine.sound_manager) else tracks[0]
	for ti in range(tracks.size()):
		var tp: String = tracks[ti]
		track_opt.add_item(SoundManager.get_track_display_name(tp), ti)
		track_opt.set_item_metadata(ti, tp)
		if tp == cur_track:
			track_opt.selected = ti
	track_opt.disabled = (cur_mode != "repeat_one")
	track_row.modulate = Color(1, 1, 1, 1.0 if cur_mode == "repeat_one" else 0.5)
	track_row.add_child(track_opt)
	vbox.add_child(track_row)

	mode_opt.item_selected.connect(func(idx: int):
		var m_val: String = str(mode_opt.get_item_metadata(idx))
		track_opt.disabled = (m_val != "repeat_one")
		track_row.modulate = Color(1, 1, 1, 1.0 if m_val == "repeat_one" else 0.5)
		if engine.sound_manager and engine.sound_manager.has_method("set_music_mode"):
			engine.sound_manager.set_music_mode(m_val)
	)
	track_opt.item_selected.connect(func(idx: int):
		var t_val: String = str(track_opt.get_item_metadata(idx))
		if engine.sound_manager and engine.sound_manager.has_method("set_selected_music_track"):
			engine.sound_manager.set_selected_music_track(t_val)
	)

	var done_btn := Button.new()
	done_btn.text = "Close"
	done_btn.custom_minimum_size = Vector2(0, 38)
	done_btn.pressed.connect(func():
		if is_instance_valid(ac): ac.queue_free()
	)
	vbox.add_child(done_btn)
	hud.apply_custom_font(ac)



func toggle_settings_menu() -> void:
	if hud.settings_canvas and is_instance_valid(hud.settings_canvas):
		if hud._settings_closing: return
		hud._settings_closing = true
		var c_ref := hud.settings_canvas
		hud.settings_canvas = null
		var bg_n := c_ref.get_node_or_null("PauseScrim") as Control
		var root_n := c_ref.get_node_or_null("PauseRoot") as Control
		var tw := c_ref.create_tween().set_parallel(true)
		if bg_n:
			tw.tween_property(bg_n, "modulate:a", 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if root_n:
			root_n.pivot_offset = root_n.size * 0.5
			tw.tween_property(root_n, "scale", Vector2(0.90, 0.90), 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			tw.tween_property(root_n, "modulate:a", 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.chain().tween_callback(func():
			hud._settings_closing = false
			if is_instance_valid(c_ref): c_ref.queue_free()
		)
		return
	hud._settings_closing = false

	hud.hide_card_preview()
	hud.hide_player_station_preview()
	hud.settings_canvas = CanvasLayer.new()
	hud.settings_canvas.name = "SettingsMenuUI"
	hud.settings_canvas.layer = 115
	engine.add_child(hud.settings_canvas)

	var vp_sz := engine.get_viewport().get_visible_rect().size
	var is_compact := vp_sz.x < 820.0 or vp_sz.y < 520.0

	# Translucent deep-navy scrim keeping the 3D tabletop softly visible
	var bg := ColorRect.new()
	bg.name = "PauseScrim"
	bg.color = Color(0.04, 0.07, 0.14, 0.90)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.modulate.a = 0.0
	hud.settings_canvas.add_child(bg)

	var empty_st := StyleBoxEmpty.new()
	var focus_pill := HUDManager._make_bezier_stylebox(22, 22, 6, 6, Color(1.35, 1.25, 1.05, 1.0))

	var gold_col := Color(0.96, 0.88, 0.62, 1.0)
	var bronze_col := Color(0.84, 0.38, 0.12, 1.0)
	var sage_col := Color(0.58, 0.88, 0.64, 1.0)
	var danger_col := Color(0.92, 0.42, 0.34, 1.0)
	var muted_gold := Color(0.76, 0.72, 0.58, 0.85)

	var _make_pause_btn := func(lbl_txt: String, norm_col: Color, hov_col: Color, fsize: int, align_left: bool = true) -> Button:
		var b := Button.new()
		b.text = lbl_txt
		b.flat = true
		b.focus_mode = Control.FOCUS_ALL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT if align_left else HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size = Vector2(240 if is_compact else 300, 34 if is_compact else 40)
		b.add_theme_font_size_override("font_size", fsize)
		b.add_theme_color_override("font_color", norm_col)
		b.add_theme_color_override("font_hover_color", hov_col)
		b.add_theme_color_override("font_focus_color", hov_col)
		b.add_theme_color_override("font_pressed_color", hov_col)
		b.add_theme_color_override("font_disabled_color", Color(0.50, 0.50, 0.52, 0.40))
		b.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.52))
		b.add_theme_constant_override("shadow_offset_x", 0)
		b.add_theme_constant_override("shadow_offset_y", 2)
		b.add_theme_constant_override("shadow_outline_size", 2)
		for sk in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(sk, empty_st)
		b.add_theme_stylebox_override("focus", focus_pill)
		b.mouse_entered.connect(func():
			if not b.disabled: b.grab_focus()
		)
		return b

	var center := CenterContainer.new()
	center.name = "PauseRoot"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	hud.settings_canvas.add_child(center)

	var main_vbox := VBoxContainer.new()
	main_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	main_vbox.add_theme_constant_override("separation", 14 if is_compact else 24)
	center.add_child(main_vbox)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34 if is_compact else 52)
	title.add_theme_color_override("font_color", Color(0.98, 0.89, 0.56, 1.0))
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 5)
	title.add_theme_constant_override("shadow_outline_size", 6)
	main_vbox.add_child(title)

	var cols_hbox := HBoxContainer.new()
	cols_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	cols_hbox.add_theme_constant_override("separation", 28 if is_compact else 72)
	main_vbox.add_child(cols_hbox)

	var btn_fs := 17 if is_compact else 20

	# Left Column: Match & Session Actions
	var left_col := VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 6 if is_compact else 10)
	cols_hbox.add_child(left_col)

	var hdr_match := Label.new()
	hdr_match.text = "MATCH"
	hdr_match.add_theme_font_size_override("font_size", 12)
	hdr_match.add_theme_color_override("font_color", muted_gold)
	left_col.add_child(hdr_match)

	var resume_btn: Button = _make_pause_btn.call("Resume Game", sage_col, bronze_col, btn_fs)
	resume_btn.pressed.connect(func(): toggle_settings_menu())
	left_col.add_child(resume_btn)

	var save_btn: Button = _make_pause_btn.call("Save Game", gold_col, bronze_col, btn_fs)
	save_btn.pressed.connect(func():
		if engine.has_method("save_game_to_disk") and engine.save_game_to_disk():
			save_btn.text = "Game Saved ✓"
	)
	left_col.add_child(save_btn)

	var load_g_btn: Button = _make_pause_btn.call("Load Saved Game", gold_col, bronze_col, btn_fs)
	load_g_btn.disabled = not FileAccess.file_exists("user://savegame.json")
	load_g_btn.pressed.connect(func():
		toggle_settings_menu()
		if engine.has_method("load_game_from_disk"): engine.load_game_from_disk()
	)
	left_col.add_child(load_g_btn)

	var undo_btn: Button = _make_pause_btn.call("Undo Last Action", gold_col, bronze_col, btn_fs)
	undo_btn.disabled = engine.is_network_multiplayer() or engine.undo_stack.is_empty()
	undo_btn.pressed.connect(func():
		toggle_settings_menu()
		if engine.has_method("undo_last_action"): engine.undo_last_action()
	)
	left_col.add_child(undo_btn)

	var log_btn: Button = _make_pause_btn.call("Match Event Log", gold_col, bronze_col, btn_fs)
	log_btn.pressed.connect(func():
		toggle_settings_menu()
		toggle_match_log()
	)
	left_col.add_child(log_btn)

	if engine.is_network_multiplayer():
		var resync_btn: Button = _make_pause_btn.call("Resync Table State", gold_col, bronze_col, btn_fs)
		resync_btn.pressed.connect(func():
			toggle_settings_menu()
			if engine.network_manager != null and engine.network_manager.is_hosting:
				engine.sync_network_state(true)
			else:
				engine.network_manager.dispatch_game_action("REQUEST_RESYNC", {})
			hud.show_toast("Table state resynced", Color(0.55, 0.90, 1.0, 1.0))
		)
		left_col.add_child(resync_btn)

	var concede_btn: Button = _make_pause_btn.call("Concede Game", danger_col, bronze_col, btn_fs)
	concede_btn.pressed.connect(func():
		toggle_settings_menu()
		if hud.has_method("open_choice_popup"):
			hud.open_choice_popup("CONCEDE GAME?", ["Yes, Concede", "Cancel"], func(ci: int):
				if ci == 0 and engine.has_method("concede_game"):
					engine.concede_game(engine.local_player_id)
			)
	)
	left_col.add_child(concede_btn)

	var reset_btn: Button = _make_pause_btn.call("Return to Main Menu", gold_col, bronze_col, btn_fs)
	reset_btn.pressed.connect(func():
		toggle_settings_menu()
		engine.reset_game_and_reselect_decks()
	)
	left_col.add_child(reset_btn)

	var quit_btn: Button = _make_pause_btn.call("Quit Game", danger_col, bronze_col, btn_fs)
	quit_btn.pressed.connect(func():
		if is_instance_valid(engine) and engine.get_tree():
			engine.get_tree().quit()
	)
	left_col.add_child(quit_btn)

	# Right Column: Settings & Controls
	var right_col := VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 6 if is_compact else 10)
	cols_hbox.add_child(right_col)

	var hdr_set := Label.new()
	hdr_set.text = "SETTINGS"
	hdr_set.add_theme_font_size_override("font_size", 12)
	hdr_set.add_theme_color_override("font_color", muted_gold)
	right_col.add_child(hdr_set)

	var audio_btn: Button = _make_pause_btn.call("Audio & Volume...", gold_col, bronze_col, btn_fs)
	audio_btn.pressed.connect(func(): open_audio_settings_dialog())
	right_col.add_child(audio_btn)

	var kb_btn: Button = _make_pause_btn.call("Keyboard Controls...", gold_col, bronze_col, btn_fs)
	kb_btn.pressed.connect(func(): open_keybinds_dialog())
	right_col.add_child(kb_btn)

	var _sf_label := func() -> String:
		var t_id: String = str(engine.current_playmat_theme) if "current_playmat_theme" in engine else "dark_slate"
		return "Table Surface: " + t_id.replace("_", " ").capitalize()
	var surface_btn: Button = _make_pause_btn.call(_sf_label.call(), gold_col, bronze_col, btn_fs)
	surface_btn.pressed.connect(func():
		var themes: Array = Array(engine.TABLE_SURFACES)
		var cur_idx: int = themes.find(str(engine.current_playmat_theme))
		var next_t: String = themes[(cur_idx + 1) % themes.size()]
		engine.apply_playmat_theme(next_t)
		surface_btn.text = _sf_label.call()
	)
	right_col.add_child(surface_btn)

	var _jit_lbl := func() -> String:
		var on_v: bool = bool(engine.organic_card_jitter) if "organic_card_jitter" in engine else true
		return "Natural Placement: ON" if on_v else "Natural Placement: OFF"
	var jit_btn: Button = _make_pause_btn.call(_jit_lbl.call(), gold_col, bronze_col, btn_fs)
	jit_btn.pressed.connect(func():
		if "organic_card_jitter" in engine:
			engine.organic_card_jitter = not engine.organic_card_jitter
			if engine.has_method("_save_table_settings"): engine._save_table_settings()
			if engine.zone_manager:
				engine.zone_manager.update_battlefield_positions(true)
				if engine.zone_manager.has_method("reposition_all_piles"):
					engine.zone_manager.reposition_all_piles()
			jit_btn.text = _jit_lbl.call()
	)
	right_col.add_child(jit_btn)

	var _spd_label := func() -> String:
		if engine.controller_cursor_speed < 750.0: return "Controller Cursor: Slow"
		elif engine.controller_cursor_speed > 1150.0: return "Controller Cursor: Fast"
		return "Controller Cursor: Normal"
	var spd_btn: Button = _make_pause_btn.call(_spd_label.call(), gold_col, bronze_col, btn_fs)
	spd_btn.pressed.connect(func():
		if engine.controller_cursor_speed < 750.0: engine.controller_cursor_speed = 950.0
		elif engine.controller_cursor_speed < 1150.0: engine.controller_cursor_speed = 1350.0
		else: engine.controller_cursor_speed = 650.0
		spd_btn.text = _spd_label.call()
	)
	right_col.add_child(spd_btn)

	var ctrl_btn: Button = _make_pause_btn.call("Xbox Controller Guide", gold_col, bronze_col, btn_fs)
	ctrl_btn.pressed.connect(func():
		toggle_settings_menu()
		hud.toggle_controller_help()
	)
	right_col.add_child(ctrl_btn)

	hud.apply_custom_font(hud.settings_canvas)
	resume_btn.call_deferred("grab_focus")

	center.modulate.a = 0.0
	center.scale = Vector2(0.92, 0.92)
	center.call_deferred("set_pivot_offset", vp_sz * 0.5)
	var p_tw := hud.settings_canvas.create_tween().set_parallel(true)
	p_tw.tween_property(bg, "modulate:a", 1.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	p_tw.tween_property(center, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	p_tw.tween_property(center, "modulate:a", 1.0, 0.30).set_delay(0.04).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func toggle_table_trackers() -> void:
	if hud.tracker_canvas and is_instance_valid(hud.tracker_canvas):
		hud.tracker_canvas.queue_free()
		hud.tracker_canvas = null
		return

	hud.tracker_canvas = CanvasLayer.new()
	hud.tracker_canvas.name = "TableTrackersUI"
	hud.tracker_canvas.layer = 115
	engine.add_child(hud.tracker_canvas)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.75)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.tracker_canvas.add_child(bg)
	bg.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed: toggle_table_trackers()
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.tracker_canvas.add_child(center)

	var panel := PanelContainer.new()
	var vp_tr := engine.get_viewport().get_visible_rect().size
	panel.custom_minimum_size = Vector2(minf(680.0, vp_tr.x - 24.0), minf(520.0, vp_tr.y - 28.0))
	center.add_child(panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 10)
	panel.add_child(main_vbox)

	var hdr := HBoxContainer.new()
	main_vbox.add_child(hdr)
	var title := Label.new()
	title.text = "TABLE & PLAYER TRACKERS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	hdr.add_child(title)
	var close_b := Button.new()
	close_b.text = "Close"
	close_b.pressed.connect(func(): toggle_table_trackers())
	hdr.add_child(close_b)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(scroll)
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(vbox)

	var dn_row := HBoxContainer.new()
	dn_row.add_theme_constant_override("separation", 8)
	vbox.add_child(dn_row)
	var dn_lbl := Label.new()
	dn_lbl.text = "Battlefield Time:"
	dn_lbl.custom_minimum_size = Vector2(140, 0)
	dn_row.add_child(dn_lbl)
	for dn_val in ["", "Day", "Night"]:
		var dv: String = dn_val
		var db := Button.new()
		db.text = "None" if dv.is_empty() else dv
		db.pressed.connect(func(): engine.set_day_night(dv))
		dn_row.add_child(db)

	vbox.add_child(HSeparator.new())

	for pid in [1, 2, 3, 4]:
		var p_id: int = pid
		var p_hdr := Label.new()
		p_hdr.text = engine.get_player_display_name(p_id)
		p_hdr.add_theme_color_override("font_color", Color(0.45, 0.95, 0.45, 1.0) if p_id == 1 else Color(1.0, 0.85, 0.4, 1.0))
		vbox.add_child(p_hdr)

		var cnt_row := HBoxContainer.new()
		cnt_row.add_theme_constant_override("separation", 6)
		vbox.add_child(cnt_row)
		for cname in ["poison", "experience", "energy", "rad"]:
			var ck: String = cname
			var cur_v: int = int(engine.player_counters.get(p_id, {}).get(ck, 0))
			var b_minus := Button.new()
			b_minus.text = "-%s" % ck.left(3).capitalize()
			var b_plus := Button.new()
			b_plus.text = "+%s (%d)" % [ck.left(3).capitalize(), cur_v]
			b_minus.pressed.connect(func():
				engine.modify_player_counter(p_id, ck, -1)
				b_plus.text = "+%s (%d)" % [ck.left(3).capitalize(), int(engine.player_counters.get(p_id, {}).get(ck, 0))]
			)
			b_plus.pressed.connect(func():
				engine.modify_player_counter(p_id, ck, 1)
				b_plus.text = "+%s (%d)" % [ck.left(3).capitalize(), int(engine.player_counters.get(p_id, {}).get(ck, 0))]
			)
			cnt_row.add_child(b_minus)
			cnt_row.add_child(b_plus)

		var st_row := HBoxContainer.new()
		st_row.add_theme_constant_override("separation", 6)
		vbox.add_child(st_row)
		var mon_b := Button.new()
		mon_b.text = "Monarch"
		mon_b.pressed.connect(func(): engine.set_monarch(0 if engine.monarch_player_id == p_id else p_id))
		st_row.add_child(mon_b)

		var init_b := Button.new()
		init_b.text = "Initiative"
		init_b.pressed.connect(func(): engine.set_initiative(0 if engine.initiative_player_id == p_id else p_id))
		st_row.add_child(init_b)

		for ps_name in ["City's Blessing", "Storied"]:
			var ps_str: String = ps_name
			var ps_b := Button.new()
			ps_b.text = ps_str
			ps_b.pressed.connect(func(): engine.toggle_player_status(p_id, ps_str))
			st_row.add_child(ps_b)

		var dng_b := Button.new()
		dng_b.text = "Advance Dungeon"
		dng_b.pressed.connect(func():
			var cur_d: Dictionary = engine.player_dungeons.get(p_id, {})
			var next_rm: int = (int(cur_d.get("room", 0)) % 4) + 1
			engine.set_player_dungeon(p_id, "Dungeon", next_rm)
		)
		st_row.add_child(dng_b)

	hud.apply_custom_font(hud.tracker_canvas)





func open_keybinds_dialog() -> void:
	var existing := engine.get_node_or_null("KeybindsUI")
	if existing and is_instance_valid(existing):
		existing.queue_free()
		return

	var kc_canvas := CanvasLayer.new()
	kc_canvas.name = "KeybindsUI"
	kc_canvas.layer = 120
	kc_canvas.add_to_group("dismissible_popup")
	engine.add_child(kc_canvas)

	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.05, 0.10, 0.85)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	kc_canvas.add_child(bg)
	bg.gui_input.connect(func(ev):
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
			if not kc_canvas.has_meta("_keybind_listening"):
				kc_canvas.queue_free()
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	kc_canvas.add_child(center)

	var vp_sz := engine.get_viewport().get_visible_rect().size
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(560.0, vp_sz.x - 32.0), minf(520.0, vp_sz.y - 40.0))
	panel.add_theme_stylebox_override("panel", HUDManager._make_bezier_stylebox(40, 40, 16, 16))
	center.add_child(panel)

	var outer_v := VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 10)
	panel.add_child(outer_v)

	var title := Label.new()
	title.text = "KEYBOARD CONTROLS (CLICK TO REBIND)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45, 1.0))
	outer_v.add_child(title)

	var sub := Label.new()
	sub.text = "Esc = Back / Cancel / Pause   |   1-9 = Quick-Pick Choice   |   Tab = Next Attacker"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", Color(0.76, 0.80, 0.88, 0.9))
	outer_v.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, minf(360.0, vp_sz.y - 180.0))
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_v.add_child(scroll)

	var rows_v := VBoxContainer.new()
	rows_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_v.add_theme_constant_override("separation", 6)
	scroll.add_child(rows_v)

	var row_btns := {}
	var active_action := [""]
	var refresh_labels := func():
		for act_id in row_btns.keys():
			var b_ref: Button = row_btns[act_id]
			if is_instance_valid(b_ref):
				var kc_val: int = engine.get_keybind(act_id)
				var k_str: String = OS.get_keycode_string(kc_val)
				b_ref.text = k_str if not k_str.is_empty() else "Unbound"

	for act_id in engine.KEYBIND_ORDER:
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 10)
		rows_v.add_child(hbox)
		var lbl := Label.new()
		lbl.text = str(engine.KEYBIND_LABELS.get(act_id, act_id))
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 13)
		hbox.add_child(lbl)
		var kbtn := Button.new()
		kbtn.custom_minimum_size = Vector2(140, 32)
		var act_cap: String = act_id
		kbtn.pressed.connect(func():
			active_action[0] = act_cap
			kc_canvas.set_meta("_keybind_listening", true)
			refresh_labels.call()
			kbtn.text = "Press key..."
		)
		hbox.add_child(kbtn)
		row_btns[act_id] = kbtn
	refresh_labels.call()

	var listener := Node.new()
	var l_sc := GDScript.new()
	l_sc.source_code = """extends Node
var on_key: Callable
func _input(event: InputEvent) -> void:
	if not get_parent().has_meta("_keybind_listening"): return
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: int = event.keycode
		if kc in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]: return
		if on_key.is_valid(): on_key.call(kc)
		get_viewport().set_input_as_handled()
"""
	l_sc.reload()
	listener.set_script(l_sc)
	listener.set("on_key", func(kc: int):
		kc_canvas.remove_meta("_keybind_listening")
		if kc != KEY_ESCAPE and not active_action[0].is_empty():
			engine.set_keybind(active_action[0], kc)
		active_action[0] = ""
		refresh_labels.call()
	)
	kc_canvas.add_child(listener)

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 16)
	outer_v.add_child(foot)

	var rst_btn := Button.new()
	rst_btn.text = "Reset Defaults"
	rst_btn.custom_minimum_size = Vector2(140, 36)
	rst_btn.pressed.connect(func():
		engine.reset_keybinds()
		refresh_labels.call()
	)
	foot.add_child(rst_btn)

	var cls_btn := Button.new()
	cls_btn.text = "Close"
	cls_btn.custom_minimum_size = Vector2(120, 36)
	cls_btn.pressed.connect(func(): kc_canvas.queue_free())
	foot.add_child(cls_btn)

	hud.apply_custom_font(kc_canvas)
	cls_btn.call_deferred("grab_focus")
