class_name DeckLoader
extends Node

var engine: Node = null
var _prefetch_urls: Array[String] = []
var _prefetch_in_flight: int = 0
var _prefetch_total: int = 0
var _prefetch_done: int = 0
var _pending_deck_loads: int = 0
var _total_deck_loads: int = 0
const MOBILE_DECK_CACHE_PATH = "user://deck_cache.json"

static func validate_commander_deck(deck_dict: Dictionary) -> Dictionary:
	var warnings: Array[String] = []
	var cards: Array = deck_dict.get("cards", [])
	var cmd_str: String = str(deck_dict.get("commander", "")).strip_edges()
	var cmd_names: Array[String] = []
	for part in cmd_str.split(" | "):
		var p := part.strip_edges()
		if not p.is_empty(): cmd_names.append(p.to_lower())

	var total_count := 0
	var name_counts: Dictionary = {}
	var cmd_ci: Array[String] = []
	var has_ci_data := false
	var basic_lands := ["plains", "island", "swamp", "mountain", "forest", "wastes", "snow-covered plains", "snow-covered island", "snow-covered swamp", "snow-covered mountain", "snow-covered forest", "snow-covered wastes"]
	var relentless := ["relentless rats", "shadowborn apostle", "persistent petitioners", "dragon's approach", "rat colony", "slime against humanity", "hare apparent", "nazgul", "nazgûl", "seven dwarves"]

	for entry in cards:
		if not (entry is Dictionary): continue
		var q: int = maxi(1, int(entry.get("quantity", 1)))
		var nm: String = str(entry.get("name", "")).strip_edges()
		var nm_l := nm.to_lower()
		total_count += q
		name_counts[nm_l] = int(name_counts.get(nm_l, 0)) + q
		if nm_l in cmd_names and entry.has("color_identity") and entry["color_identity"] is Array:
			has_ci_data = true
			for c in entry["color_identity"]:
				var cs := str(c).to_upper()
				if not (cs in cmd_ci): cmd_ci.append(cs)

	# If commander is not listed inside cards array, add commander count
	for cn in cmd_names:
		if not name_counts.has(cn):
			total_count += 1

	if cmd_names.size() > 2:
		warnings.append("Too many commanders (%d; max 2 with Partner)" % cmd_names.size())
	elif cmd_names.size() == 2:
		var p_ok_cnt := 0
		for entry in cards:
			if not (entry is Dictionary): continue
			var enm_l := str(entry.get("name", "")).strip_edges().to_lower()
			if enm_l in cmd_names:
				var e_ol := str(entry.get("oracle_text", "")).to_lower()
				if "partner" in e_ol or "friends forever" in e_ol or "choose a background" in e_ol or "doctor's companion" in e_ol or "background" in str(entry.get("type_line", "")).to_lower():
					p_ok_cnt += 1
		if p_ok_cnt < 2 and cards.any(func(x): return x is Dictionary and x.has("oracle_text")):
			warnings.append("Two commanders require Partner / Friends Forever / Background / Doctor's Companion")
	if total_count != 100:
		warnings.append("Card count is %d (Commander requires 100)" % total_count)

	for nm_l in name_counts.keys():
		var cnt: int = int(name_counts[nm_l])
		if cnt > 1 and not (nm_l in basic_lands) and not (nm_l in relentless):
			warnings.append("Singleton violation: %dx %s" % [cnt, nm_l.capitalize()])

	if has_ci_data:
		for entry in cards:
			if not (entry is Dictionary): continue
			var ci = entry.get("color_identity", null)
			if ci is Array:
				for c in ci:
					var cs := str(c).to_upper()
					if not cs.is_empty() and not (cs in cmd_ci):
						warnings.append("Color Identity (CR 903.4): %s has {%s}" % [str(entry.get("name", "Card")), cs])
						break

	var summary := "✓ Legal 100-card Commander deck" if warnings.is_empty() else ("⚠ " + " | ".join(warnings.slice(0, 3)))
	return {"valid": warnings.is_empty(), "warnings": warnings, "total_count": total_count, "summary": summary}

func _load_deck_cache() -> Dictionary:
	var merged := {}
	var cm_cache = CardManager.load_cache_from_disk()
	if cm_cache is Dictionary:
		merged = cm_cache.duplicate(true)
	if FileAccess.file_exists(MOBILE_DECK_CACHE_PATH):
		var f := FileAccess.open(MOBILE_DECK_CACHE_PATH, FileAccess.READ)
		if f:
			var json := JSON.new()
			if json.parse(f.get_as_text()) == OK and json.get_data() is Dictionary:
				var u_cache: Dictionary = json.get_data()
				for k in u_cache.keys():
					if not merged.has(k):
						merged[k] = u_cache[k]
	return merged

func _save_deck_cache(cache: Dictionary) -> void:
	CardManager.save_cache_to_disk(cache)
	var f := FileAccess.open(MOBILE_DECK_CACHE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(cache))

func setup(main_engine: Node) -> void:
	engine = main_engine

func show_deck_selector_ui() -> void:
	if engine and engine.hud_manager and engine.hud_manager.has_method("set_game_setup_complete"):
		engine.hud_manager.set_game_setup_complete(false)
	var canvas := CanvasLayer.new()
	canvas.name = "DeckSelectorUI"
	engine.add_child(canvas)
	if engine and engine.sound_manager and engine.sound_manager.has_method("play_menu_music"):
		engine.sound_manager.play_menu_music("res://mental-pressure.mp3")
	canvas.tree_exited.connect(func():
		if is_instance_valid(engine) and engine.sound_manager and engine.sound_manager.has_method("stop_menu_music"):
			engine.sound_manager.stop_menu_music(2.2)
	)

	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.145, 0.30, 0.58, 1.0), Color(0.085, 0.145, 0.27, 1.0), Color(0.055, 0.085, 0.155, 1.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.52, 1.0])
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.fill = GradientTexture2D.FILL_RADIAL
	grad_tex.fill_from = Vector2(0.5, 0.54)
	grad_tex.fill_to = Vector2(0.5, 1.25)
	grad_tex.width = 512
	grad_tex.height = 512

	var bg_overlay := TextureRect.new()
	bg_overlay.texture = grad_tex
	bg_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_overlay.stretch_mode = TextureRect.STRETCH_SCALE
	bg_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(bg_overlay)

	# Drifting procedural foggy noise overlay over the radial gradient
	var fog_rect := ColorRect.new()
	fog_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fog_shader := Shader.new()
	fog_shader.code = """shader_type canvas_item;
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
	           mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.02 + vec2(17.1, 31.7);
		a *= 0.5;
	}
	return v;
}
void fragment() {
	vec2 uv = UV * vec2(2.6, 1.6);
	float t = TIME * 0.038;
	float n1 = fbm(uv + vec2(t, t * 0.42));
	float n2 = fbm(uv * 1.55 - vec2(t * 0.65, -t * 0.35));
	float fog = smoothstep(0.24, 0.78, n1 * 0.58 + n2 * 0.42);
	float radial = 1.0 - smoothstep(0.12, 0.98, length(UV - vec2(0.5, 0.52)));
	vec3 mist_col = mix(vec3(0.24, 0.46, 0.86), vec3(0.56, 0.76, 1.0), n2);
	COLOR = vec4(mist_col, fog * (0.20 + 0.22 * radial));
}"""
	var fog_mat := ShaderMaterial.new()
	fog_mat.shader = fog_shader
	fog_rect.material = fog_mat
	canvas.add_child(fog_rect)

	var vp_sz := engine.get_viewport().get_visible_rect().size
	var is_compact := vp_sz.x < 820.0 or vp_sz.y < 520.0


	# ==========================================================
	# STAGE 1: AAA TITLE SCREEN
	# ==========================================================
	var splash_center := CenterContainer.new()
	splash_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(splash_center)

	var splash_vbox := VBoxContainer.new()
	splash_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	splash_vbox.add_theme_constant_override("separation", 6 if is_compact else 10)
	splash_center.add_child(splash_vbox)

	var title_wrap := Control.new()
	title_wrap.custom_minimum_size = Vector2(560 if is_compact else 860, 56 if is_compact else 84)
	title_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	splash_vbox.add_child(title_wrap)

	var hero_title := Label.new()
	hero_title.text = "COMMANDER AT HOME"
	hero_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	hero_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hero_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hero_title.add_theme_font_size_override("font_size", 38 if is_compact else 62)
	hero_title.add_theme_color_override("font_color", Color(0.98, 0.89, 0.56, 1.0))
	hero_title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
	hero_title.add_theme_constant_override("shadow_offset_x", 0)
	hero_title.add_theme_constant_override("shadow_offset_y", 5)
	hero_title.add_theme_constant_override("shadow_outline_size", 6)
	title_wrap.add_child(hero_title)

	var title_spacer := Control.new()
	title_spacer.custom_minimum_size = Vector2(0, 24 if is_compact else 54)
	splash_vbox.add_child(title_spacer)

	var empty_menu_style := StyleBoxEmpty.new()
	var light_gold_col := Color(0.96, 0.88, 0.62, 1.0)
	var deep_bronze_col := Color(0.80, 0.36, 0.11, 1.0)
	var make_title_btn := func(btn_label: String) -> Button:
		var b := Button.new()
		b.text = btn_label
		b.flat = true
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(320, 34 if is_compact else 40)
		b.add_theme_font_size_override("font_size", 18 if is_compact else 22)
		b.add_theme_color_override("font_color", light_gold_col)
		b.add_theme_color_override("font_hover_color", deep_bronze_col)
		b.add_theme_color_override("font_focus_color", deep_bronze_col)
		b.add_theme_color_override("font_pressed_color", deep_bronze_col)
		b.add_theme_color_override("font_disabled_color", Color(0.55, 0.50, 0.38, 0.55))
		b.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.48))
		b.add_theme_constant_override("shadow_offset_x", 0)
		b.add_theme_constant_override("shadow_offset_y", 1)
		b.add_theme_constant_override("shadow_outline_size", 2)
		for st_k in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(st_k, empty_menu_style)
		b.mouse_entered.connect(func():
			if not b.disabled: b.grab_focus()
		)
		return b

	var splash_play_btn: Button = make_title_btn.call("SINGLE PLAYER")
	splash_vbox.add_child(splash_play_btn)

	var splash_mp_btn: Button = make_title_btn.call("MULTIPLAYER")
	splash_vbox.add_child(splash_mp_btn)

	var splash_resume_btn: Button = make_title_btn.call("RESUME SAVED GAME")
	splash_resume_btn.pressed.connect(func():
		var save_ok: bool = "SAVE_GAME_PATH" in engine and FileAccess.file_exists(engine.SAVE_GAME_PATH)
		if not save_ok:
			if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
				engine.hud_manager.show_toast("No saved game found yet.", Color(0.95, 0.78, 0.35, 1.0))
			return
		if engine.has_method("load_game_from_disk") and engine.load_game_from_disk():
			if engine.has_method("play_room_entry_transition"):
				engine.play_room_entry_transition(canvas)
			else:
				canvas.queue_free()
			if engine.sound_manager and engine.sound_manager.has_method("start_game_playlist"):
				engine.sound_manager.start_game_playlist()
			if engine.has_method("refresh_playable_card_glows"):
				engine.refresh_playable_card_glows()
			if engine.has_method("resume_gameplay_after_decision"):
				engine.resume_gameplay_after_decision()
		else:
			if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
				engine.hud_manager.show_toast("Saved game's deck(s) are missing — removed corrupted save.", Color(1.0, 0.45, 0.35, 1.0))
	)
	splash_vbox.add_child(splash_resume_btn)

	var splash_lib_btn: Button = make_title_btn.call("DECK MANAGEMENT")
	splash_vbox.add_child(splash_lib_btn)

	var splash_set_btn: Button = make_title_btn.call("SETTINGS")
	splash_vbox.add_child(splash_set_btn)

	var splash_quit_btn: Button = make_title_btn.call("QUIT GAME")
	splash_quit_btn.pressed.connect(func():
		if is_instance_valid(engine) and engine.get_tree():
			engine.get_tree().quit()
	)
	splash_vbox.add_child(splash_quit_btn)

	splash_play_btn.call_deferred("grab_focus")

	var _title_btns: Array[Button] = [splash_play_btn, splash_mp_btn, splash_resume_btn, splash_lib_btn, splash_set_btn, splash_quit_btn]
	for tb in _title_btns:
		var btn_wrap := Control.new()
		btn_wrap.custom_minimum_size = Vector2(340, 36 if is_compact else 42)
		btn_wrap.mouse_filter = Control.MOUSE_FILTER_PASS
		var b_idx := tb.get_index()
		splash_vbox.remove_child(tb)
		splash_vbox.add_child(btn_wrap)
		splash_vbox.move_child(btn_wrap, b_idx)
		tb.set_anchors_preset(Control.PRESET_FULL_RECT)
		btn_wrap.add_child(tb)
		tb.modulate.a = 0.0
		tb.position.y = -24.0

	hero_title.modulate.a = 0.0
	hero_title.position.y = 56.0
	var intro_tw := canvas.create_tween().set_parallel(true)
	intro_tw.tween_property(hero_title, "modulate:a", 1.0, 1.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	intro_tw.tween_property(hero_title, "position:y", 0.0, 1.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for idx in range(_title_btns.size()):
		var tb := _title_btns[idx]
		var delay := 0.95 + float(idx) * 0.16
		intro_tw.tween_property(tb, "modulate:a", 1.0, 0.68).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		intro_tw.tween_property(tb, "position:y", 0.0, 0.72).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	# ==========================================================
	# STAGE 2A: AAA FULL-SCREEN DECK MANAGEMENT & SETTINGS
	# ==========================================================
	var aaa_empty_style := StyleBoxEmpty.new()
	var aaa_focus_pill := HUDManager._make_bezier_stylebox(12, 12, 6, 6, Color(1.35, 1.25, 1.05, 1.0))
	var aaa_glass_style := HUDManager._make_bezier_stylebox(14, 14, 6, 6)
	var aaa_glass_hover := HUDManager._make_bezier_stylebox(14, 14, 6, 6, Color(1.35, 1.40, 1.55, 1.0))

	var aaa_gold_col := Color(0.96, 0.88, 0.62, 1.0)
	var aaa_bronze_col := Color(0.84, 0.38, 0.12, 1.0)
	var aaa_del_col := Color(0.92, 0.38, 0.32, 1.0)
	var _style_aaa_btn := func(b: Button, norm_col: Color, hov_col: Color, fsize: int):
		b.flat = true
		b.focus_mode = Control.FOCUS_ALL
		b.add_theme_font_size_override("font_size", fsize)
		b.add_theme_color_override("font_color", norm_col)
		b.add_theme_color_override("font_hover_color", hov_col)
		b.add_theme_color_override("font_focus_color", hov_col)
		b.add_theme_color_override("font_pressed_color", hov_col)
		b.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.48))
		b.add_theme_constant_override("shadow_offset_x", 0)
		b.add_theme_constant_override("shadow_offset_y", 2)
		b.add_theme_constant_override("shadow_outline_size", 2)
		for sk in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(sk, aaa_empty_style)
		b.add_theme_stylebox_override("focus", aaa_focus_pill)

	var center_container := MarginContainer.new()
	center_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	center_container.add_theme_constant_override("margin_left", 20 if is_compact else 48)
	center_container.add_theme_constant_override("margin_right", 20 if is_compact else 48)
	center_container.add_theme_constant_override("margin_top", 14 if is_compact else 26)
	center_container.add_theme_constant_override("margin_bottom", 14 if is_compact else 26)
	center_container.visible = false
	canvas.add_child(center_container)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 14 if is_compact else 22)
	center_container.add_child(root_vbox)

	var setup_hdr_hbox := HBoxContainer.new()
	setup_hdr_hbox.add_theme_constant_override("separation", 10)
	root_vbox.add_child(setup_hdr_hbox)

	var back_title_btn := Button.new()
	back_title_btn.text = "← Main Menu"
	back_title_btn.custom_minimum_size = Vector2(150, 42)
	_style_aaa_btn.call(back_title_btn, aaa_gold_col, aaa_bronze_col, 17 if is_compact else 20)
	setup_hdr_hbox.add_child(back_title_btn)

	var title := Label.new()
	title.text = "DECK MANAGEMENT"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32 if is_compact else 48)
	title.add_theme_color_override("font_color", Color(0.98, 0.89, 0.56, 1.0))
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 4)
	title.add_theme_constant_override("shadow_outline_size", 5)
	setup_hdr_hbox.add_child(title)

	var hdr_spacer := Control.new()
	hdr_spacer.custom_minimum_size = Vector2(150, 42)
	setup_hdr_hbox.add_child(hdr_spacer)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	var pages_center := CenterContainer.new()
	pages_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pages_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(pages_center)

	var pages_holder := VBoxContainer.new()
	pages_holder.custom_minimum_size = Vector2(minf(780.0, vp_sz.x - 40.0), 0)
	pages_center.add_child(pages_holder)

	# ==========================================================
	# PAGE 1: DECK LIBRARY & MAINTENANCE
	# ==========================================================
	var page_library := VBoxContainer.new()
	page_library.add_theme_constant_override("separation", 14)
	pages_holder.add_child(page_library)

	var lib_hdr := Label.new()
	lib_hdr.text = "Import decks from Moxfield or Archidekt and manage your local library."
	lib_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lib_hdr.add_theme_font_size_override("font_size", 15)
	lib_hdr.add_theme_color_override("font_color", Color(0.78, 0.85, 0.96, 0.90))
	lib_hdr.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
	lib_hdr.add_theme_constant_override("shadow_offset_y", 1)
	page_library.add_child(lib_hdr)

	var import_hbox := HBoxContainer.new()
	import_hbox.add_theme_constant_override("separation", 12)
	page_library.add_child(import_hbox)

	var url_input := LineEdit.new()
	url_input.placeholder_text = "Paste Moxfield or Archidekt URL..."
	url_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	url_input.custom_minimum_size = Vector2(0, 44)
	url_input.add_theme_stylebox_override("normal", aaa_glass_style)
	url_input.add_theme_stylebox_override("focus", aaa_glass_hover)
	import_hbox.add_child(url_input)

	var import_btn := Button.new()
	import_btn.text = "IMPORT"
	import_btn.custom_minimum_size = Vector2(116, 44)
	_style_aaa_btn.call(import_btn, aaa_gold_col, aaa_bronze_col, 17)
	import_hbox.add_child(import_btn)

	var bulk_hbox := HBoxContainer.new()
	bulk_hbox.add_theme_constant_override("separation", 12)
	page_library.add_child(bulk_hbox)

	var site_opt := HUDManager.ScrollableSelectButton.new(engine.hud_manager, "IMPORT SOURCE")
	site_opt.custom_minimum_size = Vector2(138, 44)
	site_opt.add_item("Archidekt")
	site_opt.add_item("Moxfield")
	site_opt.add_theme_stylebox_override("normal", aaa_glass_style)
	site_opt.add_theme_stylebox_override("hover", aaa_glass_hover)
	site_opt.add_theme_stylebox_override("focus", aaa_glass_hover)
	bulk_hbox.add_child(site_opt)

	var user_input := LineEdit.new()
	user_input.placeholder_text = "Username (import all Commander decks)..."
	user_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	user_input.custom_minimum_size = Vector2(0, 44)
	user_input.add_theme_stylebox_override("normal", aaa_glass_style)
	user_input.add_theme_stylebox_override("focus", aaa_glass_hover)
	bulk_hbox.add_child(user_input)

	var bulk_btn := Button.new()
	bulk_btn.text = "IMPORT ALL"
	bulk_btn.custom_minimum_size = Vector2(124, 44)
	_style_aaa_btn.call(bulk_btn, aaa_gold_col, aaa_bronze_col, 17)
	bulk_hbox.add_child(bulk_btn)

	var bulk_status_vbox := VBoxContainer.new()
	bulk_status_vbox.add_theme_constant_override("separation", 6)
	bulk_status_vbox.visible = false
	page_library.add_child(bulk_status_vbox)

	var bulk_progress := ProgressBar.new()
	bulk_progress.min_value = 0.0
	bulk_progress.max_value = 100.0
	bulk_progress.value = 0.0
	bulk_progress.custom_minimum_size = Vector2(0, 20)
	bulk_progress.show_percentage = true
	bulk_status_vbox.add_child(bulk_progress)

	var bulk_status_lbl := Label.new()
	bulk_status_lbl.text = ""
	bulk_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bulk_status_lbl.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0, 1.0))
	bulk_status_vbox.add_child(bulk_status_lbl)

	var lib_div := HBoxContainer.new()
	lib_div.alignment = BoxContainer.ALIGNMENT_CENTER
	lib_div.add_theme_constant_override("separation", 12)
	page_library.add_child(lib_div)
	var ld_l := ColorRect.new(); ld_l.color = Color(0.95, 0.86, 0.56, 0.30); ld_l.custom_minimum_size = Vector2(100, 1); ld_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ld_txt := Label.new(); ld_txt.text = "SAVED DECKS"; ld_txt.add_theme_font_size_override("font_size", 14); ld_txt.add_theme_color_override("font_color", Color(0.96, 0.96, 0.98, 0.90))
	var ld_r := ColorRect.new(); ld_r.color = Color(0.95, 0.86, 0.56, 0.30); ld_r.custom_minimum_size = Vector2(100, 1); ld_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lib_div.add_child(ld_l); lib_div.add_child(ld_txt); lib_div.add_child(ld_r)

	var manage_hbox := HBoxContainer.new()
	manage_hbox.add_theme_constant_override("separation", 12)
	page_library.add_child(manage_hbox)

	var manage_opt := HUDManager.ScrollableSelectButton.new(engine.hud_manager, "SAVED DECKS")
	manage_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	manage_opt.custom_minimum_size = Vector2(0, 44)
	manage_opt.add_theme_stylebox_override("normal", aaa_glass_style)
	manage_opt.add_theme_stylebox_override("hover", aaa_glass_hover)
	manage_opt.add_theme_stylebox_override("focus", aaa_glass_hover)
	manage_hbox.add_child(manage_opt)

	var delete_btn := Button.new()
	delete_btn.text = "DELETE"
	delete_btn.custom_minimum_size = Vector2(106, 44)
	_style_aaa_btn.call(delete_btn, aaa_del_col, aaa_gold_col, 17)
	manage_hbox.add_child(delete_btn)

	var clear_all_btn := Button.new()
	clear_all_btn.text = "CLEAR ALL"
	clear_all_btn.custom_minimum_size = Vector2(126, 44)
	_style_aaa_btn.call(clear_all_btn, aaa_del_col, aaa_gold_col, 16)
	manage_hbox.add_child(clear_all_btn)

	var deck_info_lbl := Label.new()
	deck_info_lbl.text = ""
	deck_info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	deck_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	deck_info_lbl.add_theme_font_size_override("font_size", 15)
	deck_info_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92, 1))
	page_library.add_child(deck_info_lbl)



	# ==========================================================
	# PAGE 2: TABLE SETTINGS
	# ==========================================================
	var page_table := VBoxContainer.new()
	page_table.add_theme_constant_override("separation", 14)
	pages_holder.add_child(page_table)

	var _make_sec_hdr := func(sec_title: String) -> HBoxContainer:
		var h := HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("separation", 12)
		var ll := ColorRect.new(); ll.color = Color(0.95, 0.86, 0.56, 0.30); ll.custom_minimum_size = Vector2(88, 1); ll.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var lb := Label.new(); lb.text = sec_title; lb.add_theme_font_size_override("font_size", 14); lb.add_theme_color_override("font_color", Color(0.96, 0.96, 0.98, 0.92))
		var lr := ColorRect.new(); lr.color = Color(0.95, 0.86, 0.56, 0.30); lr.custom_minimum_size = Vector2(88, 1); lr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ll); h.add_child(lb); h.add_child(lr)
		return h

	page_table.add_child(_make_sec_hdr.call("TABLE & GAMEPLAY"))

	var tbl_grid := GridContainer.new()
	tbl_grid.columns = 1 if is_compact else 3
	tbl_grid.add_theme_constant_override("h_separation", 18)
	tbl_grid.add_theme_constant_override("v_separation", 12)
	page_table.add_child(tbl_grid)

	var pm_btn := Button.new()
	var _pm_lbl := func() -> String:
		var t_id: String = str(engine.current_playmat_theme) if "current_playmat_theme" in engine else "classic_felt"
		return "Surface: " + t_id.replace("_", " ").capitalize()
	pm_btn.text = _pm_lbl.call()
	pm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pm_btn.custom_minimum_size = Vector2(0, 46)
	_style_aaa_btn.call(pm_btn, aaa_gold_col, aaa_bronze_col, 17)
	pm_btn.pressed.connect(func():
		var themes: Array = Array(engine.TABLE_SURFACES)
		var cur_idx: int = themes.find(str(engine.current_playmat_theme))
		engine.apply_playmat_theme(themes[(cur_idx + 1) % themes.size()])
		pm_btn.text = _pm_lbl.call()
	)
	tbl_grid.add_child(pm_btn)

	var diff_btn := Button.new()
	var _diff_lbl := func() -> String:
		var d: int = int(engine.ai_controller.difficulty) if engine.ai_controller else 1
		return "AI Difficulty: Casual" if d == 0 else ("AI Difficulty: cEDH" if d == 2 else "AI Difficulty: Tuned")
	diff_btn.text = _diff_lbl.call()
	diff_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diff_btn.custom_minimum_size = Vector2(0, 46)
	_style_aaa_btn.call(diff_btn, aaa_gold_col, aaa_bronze_col, 17)
	diff_btn.pressed.connect(func():
		if engine.ai_controller:
			engine.ai_controller.difficulty = (int(engine.ai_controller.difficulty) + 1) % 3
			diff_btn.text = _diff_lbl.call()
	)
	tbl_grid.add_child(diff_btn)

	var font_toggle_btn := Button.new()
	var _font_lbl := func() -> String:
		var m_str: String = str(engine.ui_font_mode) if "ui_font_mode" in engine else "mustica"
		return "Font: MusticaPro" if m_str == "mustica" else "Font: Beleren"
	font_toggle_btn.text = _font_lbl.call()
	font_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	font_toggle_btn.custom_minimum_size = Vector2(0, 46)
	_style_aaa_btn.call(font_toggle_btn, aaa_gold_col, aaa_bronze_col, 17)
	font_toggle_btn.pressed.connect(func():
		if "ui_font_mode" in engine:
			engine.ui_font_mode = "beleren" if engine.ui_font_mode == "mustica" else "mustica"
			font_toggle_btn.text = _font_lbl.call()
			engine.hud_manager.apply_custom_font(canvas)
	)
	tbl_grid.add_child(font_toggle_btn)

	page_table.add_child(_make_sec_hdr.call("AUDIO"))

	var _make_vol_row := func(lbl_txt: String, init_val: float, on_chg: Callable) -> HBoxContainer:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 14)
		var lb := Label.new()
		lb.text = lbl_txt
		lb.custom_minimum_size = Vector2(120, 0)
		lb.add_theme_font_size_override("font_size", 17)
		lb.add_theme_color_override("font_color", aaa_gold_col)
		hb.add_child(lb)
		var sl := HSlider.new()
		sl.min_value = 0.0; sl.max_value = 1.0; sl.step = 0.05
		sl.value = init_val
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.custom_minimum_size = Vector2(0, 32)
		hb.add_child(sl)
		var pct := Label.new()
		pct.text = "%d%%" % int(round(init_val * 100.0))
		pct.custom_minimum_size = Vector2(54, 0)
		pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pct.add_theme_font_size_override("font_size", 16)
		pct.add_theme_color_override("font_color", Color(0.85, 0.90, 0.98, 0.95))
		hb.add_child(pct)
		sl.value_changed.connect(func(v: float):
			pct.text = "%d%%" % int(round(v * 100.0))
			on_chg.call(v)
		)
		return hb

	var mv_init: float = float(engine.sound_manager.master_volume) if engine.sound_manager else 0.85
	page_table.add_child(_make_vol_row.call("Master Vol", mv_init, func(v: float):
		if engine.sound_manager: engine.sound_manager.set_master_volume(v)
	))
	var sv_init: float = float(engine.sound_manager.sfx_volume) if engine.sound_manager else 0.85
	page_table.add_child(_make_vol_row.call("SFX Vol", sv_init, func(v: float):
		if engine.sound_manager: engine.sound_manager.set_sfx_volume(v)
	))
	var mus_init: float = float(engine.sound_manager.music_volume) if engine.sound_manager else 0.75
	page_table.add_child(_make_vol_row.call("Music Vol", mus_init, func(v: float):
		if engine.sound_manager: engine.sound_manager.set_music_volume(v)
	))

	# ==========================================================
	# PAGE 3: PLAYER SETUP & LAUNCH
	# ==========================================================
	var page_players := VBoxContainer.new()
	page_players.add_theme_constant_override("separation", 12)
	pages_holder.add_child(page_players)

	var player_dropdowns := {}
	var player_active_flags := {1: true, 2: true, 3: true, 4: true}
	var _player_names := {1: "Player 1 (You)", 2: "Player 2 (Left)", 3: "Player 3 (Across)", 4: "Player 4 (Right)"}

	var update_deck_summary := func():
		if manage_opt.get_item_count() == 0 or manage_opt.selected < 0:
			deck_info_lbl.text = "No decks cached yet. Paste a Moxfield or Archidekt URL above to import."
			return
		var key_sel = manage_opt.get_item_metadata(manage_opt.selected)
		var cache := _load_deck_cache()
		if key_sel != null and cache.has(key_sel):
			var d: Dictionary = cache[key_sel]
			var cmd_s: String = str(d.get("commander", "Unknown"))
			var val := validate_commander_deck(d)
			deck_info_lbl.text = "Commander: %s   |   %d cards   |   %s" % [cmd_s, int(val.get("total_count", 0)), str(val.get("summary", ""))]
			deck_info_lbl.add_theme_color_override("font_color", Color(0.45, 0.92, 0.55, 1.0) if bool(val.get("valid", false)) else Color(1.0, 0.72, 0.30, 1.0))
		else:
			deck_info_lbl.text = ""

	var populate_all_dropdowns = func():
		var cache := _load_deck_cache()
		var all_opts: Array = [manage_opt]
		for pid in player_dropdowns.keys():
			all_opts.append(player_dropdowns[pid])
		var sorted_keys: Array = cache.keys()
		sorted_keys.sort_custom(func(a, b) -> bool:
			var name_a: String = str(cache[a].get("deckName", str(a))).to_lower()
			var name_b: String = str(cache[b].get("deckName", str(b))).to_lower()
			if name_a == name_b:
				return str(a) < str(b)
			return name_a < name_b
		)
		var shuffled_indices: Array[int] = []
		if not cache.is_empty():
			for k_i in range(cache.size()): shuffled_indices.append(k_i)
			shuffled_indices.shuffle()
		var player_slot := 0
		for opt in all_opts:
			var current_sel = opt.get_item_metadata(opt.selected) if opt.get_item_count() > 0 and opt.selected >= 0 else null
			opt.clear()
			if cache.is_empty():
				opt.add_item("No cached decks found. Import in Tab 1.")
				opt.disabled = true
			else:
				opt.disabled = false
				for key in sorted_keys:
					var deck_name: String = str(cache[key].get("deckName", str(key)))
					opt.add_item(deck_name)
					opt.set_item_metadata(opt.get_item_count() - 1, key)
				var restored := false
				if current_sel != null:
					for idx in range(opt.get_item_count()):
						if opt.get_item_metadata(idx) == current_sel:
							opt.select(idx)
							restored = true
							break
				if not restored and opt != manage_opt and opt.get_item_count() > 0:
					var rand_idx: int = shuffled_indices[player_slot % shuffled_indices.size()] if not shuffled_indices.is_empty() else (randi() % opt.get_item_count())
					opt.select(rand_idx)
					player_slot += 1
		delete_btn.disabled = cache.is_empty()
		clear_all_btn.disabled = cache.is_empty()
		update_deck_summary.call()

	manage_opt.item_selected.connect(func(_idx: int): update_deck_summary.call())
	delete_btn.pressed.connect(func():
		if manage_opt.get_item_count() == 0 or manage_opt.selected < 0: return
		var key_to_remove = manage_opt.get_item_metadata(manage_opt.selected)
		if key_to_remove == null: return
		var cache := _load_deck_cache()
		if cache.has(key_to_remove):
			cache.erase(key_to_remove)
			_save_deck_cache(cache)
			populate_all_dropdowns.call()
	)
	clear_all_btn.pressed.connect(func():
		var cache := _load_deck_cache()
		if cache.is_empty(): return
		var cnt := cache.size()
		var confirm_layer := CanvasLayer.new()
		confirm_layer.layer = 110
		canvas.add_child(confirm_layer)
		var scrim := ColorRect.new()
		scrim.color = Color(0.03, 0.05, 0.10, 0.78)
		scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
		scrim.mouse_filter = Control.MOUSE_FILTER_STOP
		confirm_layer.add_child(scrim)
		var ctr := CenterContainer.new()
		ctr.set_anchors_preset(Control.PRESET_FULL_RECT)
		confirm_layer.add_child(ctr)
		var pan := PanelContainer.new()
		pan.add_theme_stylebox_override("panel", HUDManager._make_bezier_stylebox(44, 44, 22, 22))
		ctr.add_child(pan)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 16)
		pan.add_child(vb)
		var msg := Label.new()
		msg.text = "Clear all %d saved decks from Deck Management?" % cnt
		msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		msg.add_theme_font_size_override("font_size", 18)
		msg.add_theme_color_override("font_color", Color(0.96, 0.88, 0.62, 1.0))
		vb.add_child(msg)
		var hb := HBoxContainer.new()
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_theme_constant_override("separation", 24)
		vb.add_child(hb)
		var yes_b := Button.new()
		yes_b.text = "CLEAR ALL (%d)" % cnt
		yes_b.custom_minimum_size = Vector2(160, 42)
		_style_aaa_btn.call(yes_b, aaa_del_col, aaa_gold_col, 16)
		yes_b.pressed.connect(func():
			confirm_layer.queue_free()
			_save_deck_cache({})
			populate_all_dropdowns.call()
			if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
				engine.hud_manager.show_toast("Cleared all %d saved decks." % cnt, Color(0.95, 0.78, 0.35, 1.0))
		)
		hb.add_child(yes_b)
		var no_b := Button.new()
		no_b.text = "CANCEL"
		no_b.custom_minimum_size = Vector2(120, 42)
		_style_aaa_btn.call(no_b, aaa_gold_col, aaa_bronze_col, 16)
		no_b.pressed.connect(func(): confirm_layer.queue_free())
		hb.add_child(no_b)
		if engine.hud_manager and engine.hud_manager.has_method("apply_custom_font"):
			engine.hud_manager.apply_custom_font(confirm_layer)
	)

	var _make_sleeve_thumb := func(path: String) -> Texture2D:
		if not path.is_empty() and FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img and not img.is_empty():
				img.resize(140, 194, Image.INTERPOLATE_LANCZOS)
				return ImageTexture.create_from_image(img)
		var def_tex: Texture2D = load("res://card_back.jpg") as Texture2D
		if def_tex != null:
			var def_img: Image = def_tex.get_image()
			if def_img and not def_img.is_empty():
				var dup_img: Image = def_img.duplicate() as Image
				dup_img.resize(140, 194, Image.INTERPOLATE_LANCZOS)
				return ImageTexture.create_from_image(dup_img)
		var fb := Image.create(140, 194, false, Image.FORMAT_RGBA8)
		fb.fill(Color(0.10, 0.17, 0.34, 1.0))
		return ImageTexture.create_from_image(fb)

	var _make_playmat_thumb := func(path: String) -> Texture2D:
		if not path.is_empty() and FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img and not img.is_empty():
				img.resize(260, 152, Image.INTERPOLATE_LANCZOS)
				return ImageTexture.create_from_image(img)
		var def_tex: Texture2D = engine._get_default_player_playmat_texture() if engine.has_method("_get_default_player_playmat_texture") else null
		if def_tex != null:
			var def_img := def_tex.get_image()
			if def_img and not def_img.is_empty():
				var dup_img := def_img.duplicate()
				dup_img.resize(260, 152, Image.INTERPOLATE_LANCZOS)
				return ImageTexture.create_from_image(dup_img)
		var fb := Image.create(260, 152, false, Image.FORMAT_RGBA8)
		fb.fill(Color(0.11, 0.13, 0.17, 1.0))
		return ImageTexture.create_from_image(fb)

	# ==========================================================
	# STAGE 2B: AAA FULL-SCREEN SINGLE PLAYER SCREEN
	# ==========================================================
	var single_player_screen := MarginContainer.new()
	single_player_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	single_player_screen.add_theme_constant_override("margin_left", 20 if is_compact else 48)
	single_player_screen.add_theme_constant_override("margin_right", 20 if is_compact else 48)
	single_player_screen.add_theme_constant_override("margin_top", 14 if is_compact else 26)
	single_player_screen.add_theme_constant_override("margin_bottom", 14 if is_compact else 26)
	single_player_screen.visible = false
	canvas.add_child(single_player_screen)

	var sp_root_vbox := VBoxContainer.new()
	sp_root_vbox.add_theme_constant_override("separation", 10 if is_compact else 16)
	single_player_screen.add_child(sp_root_vbox)

	var sp_empty_style := StyleBoxEmpty.new()
	var sp_focus_pill := HUDManager._make_bezier_stylebox(12, 12, 6, 6, Color(1.35, 1.25, 1.05, 1.0))
	var sp_gold_col := Color(0.96, 0.88, 0.62, 1.0)
	var sp_bronze_col := Color(0.84, 0.38, 0.12, 1.0)
	var sp_green_col := Color(0.38, 0.78, 0.42, 1.0)
	var sp_sage_col := Color(0.58, 0.86, 0.62, 1.0)
	var sp_off_col := Color(0.82, 0.34, 0.12, 1.0)

	var _style_sp_text_btn := func(b: Button, norm_col: Color, hov_col: Color, fsize: int, use_focus_pill: bool = false):
		b.flat = true
		b.focus_mode = Control.FOCUS_ALL
		b.add_theme_font_size_override("font_size", fsize)
		b.add_theme_color_override("font_color", norm_col)
		b.add_theme_color_override("font_hover_color", hov_col)
		b.add_theme_color_override("font_focus_color", hov_col)
		b.add_theme_color_override("font_pressed_color", hov_col)
		b.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.48))
		b.add_theme_constant_override("shadow_offset_x", 0)
		b.add_theme_constant_override("shadow_offset_y", 2)
		b.add_theme_constant_override("shadow_outline_size", 2)
		for sk in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(sk, sp_empty_style)
		b.add_theme_stylebox_override("focus", (sp_focus_pill as StyleBox) if use_focus_pill else (sp_empty_style as StyleBox))

	# Top Header Row: Main Menu | SINGLE PLAYER | Spacer
	var sp_hdr_hbox := HBoxContainer.new()
	sp_root_vbox.add_child(sp_hdr_hbox)

	var sp_back_btn := Button.new()
	sp_back_btn.text = "← Main Menu"
	sp_back_btn.custom_minimum_size = Vector2(150, 42)
	_style_sp_text_btn.call(sp_back_btn, sp_gold_col, sp_bronze_col, 17 if is_compact else 20, true)
	sp_hdr_hbox.add_child(sp_back_btn)

	var sp_title_lbl := Label.new()
	sp_title_lbl.text = "SINGLE PLAYER"
	sp_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sp_title_lbl.add_theme_font_size_override("font_size", 32 if is_compact else 48)
	sp_title_lbl.add_theme_color_override("font_color", Color(0.98, 0.89, 0.56, 1.0))
	sp_title_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
	sp_title_lbl.add_theme_constant_override("shadow_offset_x", 0)
	sp_title_lbl.add_theme_constant_override("shadow_offset_y", 4)
	sp_title_lbl.add_theme_constant_override("shadow_outline_size", 5)
	sp_hdr_hbox.add_child(sp_title_lbl)

	var sp_hdr_spacer := Control.new()
	sp_hdr_spacer.custom_minimum_size = Vector2(150, 42)
	sp_hdr_hbox.add_child(sp_hdr_spacer)

	# Centered Deck Selector Bar: [96px spacer] < [ Deck Banner ] > Random
	var sp_deck_center := CenterContainer.new()
	sp_root_vbox.add_child(sp_deck_center)

	var p1_deck_row := HBoxContainer.new()
	p1_deck_row.alignment = BoxContainer.ALIGNMENT_CENTER
	p1_deck_row.add_theme_constant_override("separation", 10)
	sp_deck_center.add_child(p1_deck_row)

	var deck_left_bal := Control.new()
	deck_left_bal.custom_minimum_size = Vector2(96, 44)
	p1_deck_row.add_child(deck_left_bal)

	var prev_btn := Button.new()
	prev_btn.text = "◀"
	prev_btn.custom_minimum_size = Vector2(44, 46)
	_style_sp_text_btn.call(prev_btn, sp_gold_col, sp_bronze_col, 18, true)
	p1_deck_row.add_child(prev_btn)

	var deck_banner_style := HUDManager._make_bezier_stylebox(18, 18, 6, 6)
	var deck_banner_hover := HUDManager._make_bezier_stylebox(18, 18, 6, 6, Color(1.35, 1.40, 1.55, 1.0))

	var option_btn := HUDManager.ScrollableSelectButton.new(engine.hud_manager, "CHOOSE YOUR DECK")
	option_btn.custom_minimum_size = Vector2(260 if is_compact else 440, 48)
	option_btn.clip_text = false
	option_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	option_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	option_btn.add_theme_font_size_override("font_size", 15 if is_compact else 18)
	option_btn.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90, 1.0))
	option_btn.add_theme_stylebox_override("normal", deck_banner_style)
	option_btn.add_theme_stylebox_override("hover", deck_banner_hover)
	option_btn.add_theme_stylebox_override("focus", deck_banner_hover)
	p1_deck_row.add_child(option_btn)
	player_dropdowns[1] = option_btn

	var next_btn := Button.new()
	next_btn.text = "▶"
	next_btn.custom_minimum_size = Vector2(44, 46)
	_style_sp_text_btn.call(next_btn, sp_gold_col, sp_bronze_col, 18, true)
	p1_deck_row.add_child(next_btn)

	var rand_p1_btn := Button.new()
	rand_p1_btn.text = "Random"
	rand_p1_btn.custom_minimum_size = Vector2(96, 46)
	_style_sp_text_btn.call(rand_p1_btn, sp_sage_col, sp_gold_col, 17 if is_compact else 19, true)
	p1_deck_row.add_child(rand_p1_btn)

	# Main 2-Column Content Row: Commander Preview (Left) | Sleeve & Playmat + Players (Right)
	var sp_body_hbox := HBoxContainer.new()
	sp_body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp_body_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	sp_body_hbox.add_theme_constant_override("separation", 20 if is_compact else 52)
	sp_root_vbox.add_child(sp_body_hbox)

	var cmd_preview_wrap := CenterContainer.new()
	cmd_preview_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp_body_hbox.add_child(cmd_preview_wrap)

	var cmd_card_frame := PanelContainer.new()
	var cmd_frame_style := StyleBoxFlat.new()
	cmd_frame_style.bg_color = Color(0.04, 0.05, 0.08, 1.0)
	cmd_frame_style.border_color = Color(0.04, 0.05, 0.08, 1.0)
	cmd_frame_style.set_border_width_all(0)
	cmd_frame_style.set_corner_radius_all(14)
	cmd_frame_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	cmd_frame_style.shadow_size = 14
	cmd_card_frame.add_theme_stylebox_override("panel", cmd_frame_style)
	cmd_card_frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	cmd_preview_wrap.add_child(cmd_card_frame)

	var cmd_preview_rect := TextureRect.new()
	cmd_preview_rect.custom_minimum_size = Vector2(180 if is_compact else 285, 252 if is_compact else 398)
	cmd_preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cmd_preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cmd_preview_rect.texture = load("res://card_back.jpg") as Texture2D
	cmd_card_frame.add_child(cmd_preview_rect)

	var _cmd_preview_req_id := [0]
	var _update_cmd_preview := func():
		if not is_instance_valid(option_btn) or option_btn.get_item_count() == 0 or option_btn.selected < 0:
			return
		var sel_key: Variant = option_btn.get_item_metadata(option_btn.selected)
		if sel_key == null: return
		var cache := _load_deck_cache()
		var deck_entry: Dictionary = cache.get(sel_key, {})
		var cmd_name := ""
		var raw_cmd_str: String = str(deck_entry.get("commander", "")).strip_edges()
		if not raw_cmd_str.is_empty():
			cmd_name = raw_cmd_str.split("|")[0].strip_edges()
		elif deck_entry.get("commanders") is Array and not (deck_entry["commanders"] as Array).is_empty():
			cmd_name = str(deck_entry["commanders"][0]).strip_edges()
		if cmd_name.is_empty():
			cmd_preview_rect.texture = load("res://card_back.jpg") as Texture2D
			return
		_cmd_preview_req_id[0] += 1
		var my_req_id: int = _cmd_preview_req_id[0]
		var http_c := HTTPRequest.new()
		canvas.add_child(http_c)
		http_c.request_completed.connect(func(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
			http_c.queue_free()
			if my_req_id != _cmd_preview_req_id[0] or not is_instance_valid(cmd_preview_rect): return
			if code == 200:
				var j := JSON.new()
				if j.parse(body.get_string_from_utf8()) == OK and j.get_data() is Dictionary:
					var cd: Dictionary = j.get_data()
					var img_u := ""
					if cd.has("image_uris") and cd["image_uris"] is Dictionary:
						img_u = str(cd["image_uris"].get("normal", cd["image_uris"].get("large", "")))
					elif cd.has("card_faces") and cd["card_faces"] is Array and not cd["card_faces"].is_empty():
						img_u = str(cd["card_faces"][0].get("image_uris", {}).get("normal", ""))
					if not img_u.is_empty():
						var c_tex: Texture2D = CardManager.get_cached_image_texture(img_u)
						if c_tex != null:
							cmd_preview_rect.texture = c_tex
						else:
							CardManager.fetch_texture_deduped(img_u, func(tex: Texture2D):
								if my_req_id == _cmd_preview_req_id[0] and is_instance_valid(cmd_preview_rect) and tex != null:
									cmd_preview_rect.texture = tex
							)
		)
		http_c.request("https://api.scryfall.com/cards/named?exact=" + cmd_name.uri_encode(), ["User-Agent: MTGBrawlSim/1.0", "Accept: */*"])

	option_btn.item_selected.connect(func(_idx: int): _update_cmd_preview.call())
	prev_btn.pressed.connect(func():
		var cnt := option_btn.get_item_count()
		if cnt > 0:
			option_btn.select((option_btn.selected - 1 + cnt) % cnt)
			_update_cmd_preview.call()
	)
	next_btn.pressed.connect(func():
		var cnt := option_btn.get_item_count()
		if cnt > 0:
			option_btn.select((option_btn.selected + 1) % cnt)
			_update_cmd_preview.call()
	)
	rand_p1_btn.pressed.connect(func():
		var cnt := option_btn.get_item_count()
		if cnt > 0:
			option_btn.select(randi() % cnt)
			_update_cmd_preview.call()
	)

	# Right Column: Sleeve & Playmat + Players
	var sp_right_vbox := VBoxContainer.new()
	sp_right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_right_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp_right_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	sp_right_vbox.add_theme_constant_override("separation", 14 if is_compact else 24)
	sp_body_hbox.add_child(sp_right_vbox)

	var cos_row := HBoxContainer.new()
	cos_row.add_theme_constant_override("separation", 20 if is_compact else 44)
	cos_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sp_right_vbox.add_child(cos_row)

	var art_frame_style := StyleBoxFlat.new()
	art_frame_style.bg_color = Color(0.03, 0.04, 0.06, 0.92)
	art_frame_style.border_color = Color(0.06, 0.07, 0.10, 0.95)
	art_frame_style.set_border_width_all(3)
	art_frame_style.set_corner_radius_all(6)
	var art_frame_hover := art_frame_style.duplicate() as StyleBoxFlat
	art_frame_hover.border_color = Color(0.96, 0.84, 0.44, 1.0)

	# Sleeve Showcase
	var slv_vbox := VBoxContainer.new()
	slv_vbox.add_theme_constant_override("separation", 4)
	slv_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	cos_row.add_child(slv_vbox)

	var cur_slv: String = str(engine.player_sleeves.get(1, "")) if "player_sleeves" in engine else ""
	var sleeve_btn := Button.new()
	sleeve_btn.text = ""
	sleeve_btn.icon = _make_sleeve_thumb.call(cur_slv)
	sleeve_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sleeve_btn.expand_icon = true
	sleeve_btn.custom_minimum_size = Vector2(96 if is_compact else 132, 134 if is_compact else 184)
	sleeve_btn.add_theme_stylebox_override("normal", art_frame_style)
	sleeve_btn.add_theme_stylebox_override("hover", art_frame_hover)
	sleeve_btn.add_theme_stylebox_override("focus", art_frame_hover)
	sleeve_btn.add_theme_stylebox_override("pressed", art_frame_hover)
	slv_vbox.add_child(sleeve_btn)

	var slv_ctrl_row := HBoxContainer.new()
	slv_ctrl_row.alignment = BoxContainer.ALIGNMENT_CENTER
	slv_ctrl_row.add_theme_constant_override("separation", 4)
	slv_vbox.add_child(slv_ctrl_row)

	var slv_prev := Button.new(); slv_prev.text = "◀"; slv_prev.custom_minimum_size = Vector2(36, 36); _style_sp_text_btn.call(slv_prev, sp_gold_col, sp_bronze_col, 14, true)
	var slv_pick_btn := Button.new(); slv_pick_btn.text = "Sleeve"; slv_pick_btn.custom_minimum_size = Vector2(72, 36); _style_sp_text_btn.call(slv_pick_btn, sp_gold_col, sp_bronze_col, 14, true)
	var slv_next := Button.new(); slv_next.text = "▶"; slv_next.custom_minimum_size = Vector2(36, 36); _style_sp_text_btn.call(slv_next, sp_gold_col, sp_bronze_col, 14, true)
	slv_ctrl_row.add_child(slv_prev); slv_ctrl_row.add_child(slv_pick_btn); slv_ctrl_row.add_child(slv_next)

	var builtin_slvs: Array = engine.get_builtin_cosmetics_list("sleeve") if engine.has_method("get_builtin_cosmetics_list") else []
	var slv_paths: Array[String] = [""]
	var slv_names: Array[String] = ["Default"]
	for bi in builtin_slvs:
		slv_paths.append(str(bi["path"]))
		slv_names.append(str(bi["name"]))
	var slv_idx := [maxi(0, slv_paths.find(cur_slv))]
	var slv_sub_lbl := Label.new()
	slv_sub_lbl.text = slv_names[slv_idx[0]] if cur_slv.is_empty() or slv_paths.find(cur_slv) >= 0 else cur_slv.get_file()
	slv_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slv_sub_lbl.add_theme_font_size_override("font_size", 11)
	slv_sub_lbl.add_theme_color_override("font_color", Color(0.75, 0.80, 0.90, 0.85))
	slv_vbox.add_child(slv_sub_lbl)

	slv_prev.pressed.connect(func():
		slv_idx[0] = (slv_idx[0] - 1 + slv_paths.size()) % slv_paths.size()
		var p_path := slv_paths[slv_idx[0]]
		if engine.has_method("set_player_sleeve"): engine.set_player_sleeve(1, p_path)
		sleeve_btn.icon = _make_sleeve_thumb.call(p_path)
		slv_sub_lbl.text = slv_names[slv_idx[0]]
	)
	slv_next.pressed.connect(func():
		slv_idx[0] = (slv_idx[0] + 1) % slv_paths.size()
		var p_path := slv_paths[slv_idx[0]]
		if engine.has_method("set_player_sleeve"): engine.set_player_sleeve(1, p_path)
		sleeve_btn.icon = _make_sleeve_thumb.call(p_path)
		slv_sub_lbl.text = slv_names[slv_idx[0]]
	)

	var _open_sleeve_picker := func():
		if OS.get_name() == "Android":
			OS.request_permissions()
		var fd := FileDialog.new()
		fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		fd.access = FileDialog.ACCESS_FILESYSTEM
		fd.use_native_dialog = true
		fd.title = "Select Custom Sleeve Image for Player 1"
		fd.add_filter("*.png, *.jpg, *.jpeg, *.webp", "Image Files")
		canvas.add_child(fd)
		fd.file_selected.connect(func(path: String):
			if engine.has_method("set_player_sleeve"):
				var safe_p: String = engine.cache_custom_image_locally(path, "sleeve") if engine.has_method("cache_custom_image_locally") else path
				engine.set_player_sleeve(1, safe_p)
			sleeve_btn.icon = _make_sleeve_thumb.call(path)
			slv_sub_lbl.text = path.get_file()
			fd.queue_free()
		)
		fd.canceled.connect(func(): fd.queue_free())
		fd.popup_centered(Vector2i(700, 500))

	sleeve_btn.pressed.connect(_open_sleeve_picker)
	slv_pick_btn.pressed.connect(_open_sleeve_picker)

	# Playmat Showcase
	var mat_vbox := VBoxContainer.new()
	mat_vbox.add_theme_constant_override("separation", 4)
	mat_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	cos_row.add_child(mat_vbox)

	var cur_pm: String = str(engine.player_playmats.get(1, "")) if "player_playmats" in engine else ""
	var mat_btn := Button.new()
	mat_btn.text = ""
	mat_btn.icon = _make_playmat_thumb.call(cur_pm)
	mat_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mat_btn.expand_icon = true
	mat_btn.custom_minimum_size = Vector2(150 if is_compact else 210, 96 if is_compact else 132)
	mat_btn.add_theme_stylebox_override("normal", art_frame_style)
	mat_btn.add_theme_stylebox_override("hover", art_frame_hover)
	mat_btn.add_theme_stylebox_override("focus", art_frame_hover)
	mat_btn.add_theme_stylebox_override("pressed", art_frame_hover)
	mat_vbox.add_child(mat_btn)

	var mat_ctrl_row := HBoxContainer.new()
	mat_ctrl_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mat_ctrl_row.add_theme_constant_override("separation", 4)
	mat_vbox.add_child(mat_ctrl_row)

	var mat_prev := Button.new(); mat_prev.text = "◀"; mat_prev.custom_minimum_size = Vector2(36, 36); _style_sp_text_btn.call(mat_prev, sp_gold_col, sp_bronze_col, 14, true)
	var mat_pick_btn := Button.new(); mat_pick_btn.text = "Playmat"; mat_pick_btn.custom_minimum_size = Vector2(78, 36); _style_sp_text_btn.call(mat_pick_btn, sp_gold_col, sp_bronze_col, 14, true)
	var mat_next := Button.new(); mat_next.text = "▶"; mat_next.custom_minimum_size = Vector2(36, 36); _style_sp_text_btn.call(mat_next, sp_gold_col, sp_bronze_col, 14, true)
	mat_ctrl_row.add_child(mat_prev); mat_ctrl_row.add_child(mat_pick_btn); mat_ctrl_row.add_child(mat_next)

	var builtin_mats: Array = engine.get_builtin_cosmetics_list("playmat") if engine.has_method("get_builtin_cosmetics_list") else []
	var mat_paths: Array[String] = [""]
	var mat_names: Array[String] = ["Default"]
	for mi in builtin_mats:
		mat_paths.append(str(mi["path"]))
		mat_names.append(str(mi["name"]))
	var mat_idx := [maxi(0, mat_paths.find(cur_pm))]
	var mat_sub_lbl := Label.new()
	mat_sub_lbl.text = mat_names[mat_idx[0]] if cur_pm.is_empty() or mat_paths.find(cur_pm) >= 0 else cur_pm.get_file()
	mat_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mat_sub_lbl.add_theme_font_size_override("font_size", 11)
	mat_sub_lbl.add_theme_color_override("font_color", Color(0.75, 0.80, 0.90, 0.85))
	mat_vbox.add_child(mat_sub_lbl)

	mat_prev.pressed.connect(func():
		mat_idx[0] = (mat_idx[0] - 1 + mat_paths.size()) % mat_paths.size()
		var p_path := mat_paths[mat_idx[0]]
		if engine.has_method("set_player_playmat"): engine.set_player_playmat(1, p_path)
		mat_btn.icon = _make_playmat_thumb.call(p_path)
		mat_sub_lbl.text = mat_names[mat_idx[0]]
	)
	mat_next.pressed.connect(func():
		mat_idx[0] = (mat_idx[0] + 1) % mat_paths.size()
		var p_path := mat_paths[mat_idx[0]]
		if engine.has_method("set_player_playmat"): engine.set_player_playmat(1, p_path)
		mat_btn.icon = _make_playmat_thumb.call(p_path)
		mat_sub_lbl.text = mat_names[mat_idx[0]]
	)

	var _open_mat_picker := func():
		if OS.get_name() == "Android":
			OS.request_permissions()
		var fd := FileDialog.new()
		fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		fd.access = FileDialog.ACCESS_FILESYSTEM
		fd.use_native_dialog = true
		fd.title = "Select Custom Playmat Image for Player 1"
		fd.add_filter("*.png, *.jpg, *.jpeg, *.webp", "Image Files")
		canvas.add_child(fd)
		fd.file_selected.connect(func(path: String):
			if engine.has_method("set_player_playmat"):
				var safe_p: String = engine.cache_custom_image_locally(path, "playmat") if engine.has_method("cache_custom_image_locally") else path
				engine.set_player_playmat(1, safe_p)
			mat_btn.icon = _make_playmat_thumb.call(path)
			mat_sub_lbl.text = path.get_file()
			fd.queue_free()
		)
		fd.canceled.connect(func(): fd.queue_free())
		fd.popup_centered(Vector2i(700, 500))

	mat_btn.pressed.connect(_open_mat_picker)
	mat_pick_btn.pressed.connect(_open_mat_picker)

	# Players Section with crisp hairline dividers
	var players_hdr_row := HBoxContainer.new()
	players_hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	players_hdr_row.add_theme_constant_override("separation", 12)
	sp_right_vbox.add_child(players_hdr_row)

	var pl_line_l := ColorRect.new(); pl_line_l.color = Color(0.95, 0.86, 0.56, 0.35); pl_line_l.custom_minimum_size = Vector2(68, 1); pl_line_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var players_hdr := Label.new()
	players_hdr.text = "PLAYERS"
	players_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	players_hdr.add_theme_font_size_override("font_size", 15 if is_compact else 18)
	players_hdr.add_theme_color_override("font_color", Color(0.96, 0.96, 0.98, 0.95))
	players_hdr.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
	players_hdr.add_theme_constant_override("shadow_offset_y", 1)
	var pl_line_r := ColorRect.new(); pl_line_r.color = Color(0.95, 0.86, 0.56, 0.35); pl_line_r.custom_minimum_size = Vector2(68, 1); pl_line_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	players_hdr_row.add_child(pl_line_l); players_hdr_row.add_child(players_hdr); players_hdr_row.add_child(pl_line_r)

	var opp_row := HBoxContainer.new()
	opp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	opp_row.add_theme_constant_override("separation", 16 if is_compact else 30)
	sp_right_vbox.add_child(opp_row)

	var ai_toggles: Array[Button] = []
	for ai_pid in [2, 3, 4]:
		var ai_toggle := Button.new()
		var is_on := bool(player_active_flags.get(ai_pid, true))
		ai_toggle.text = ("P%d: ON" % ai_pid) if is_on else ("P%d: OFF" % ai_pid)
		ai_toggle.custom_minimum_size = Vector2(106, 42)
		_style_sp_text_btn.call(ai_toggle, sp_green_col if is_on else sp_off_col, sp_gold_col, 18 if is_compact else 21, true)
		var pid_cap: int = int(ai_pid)
		ai_toggle.pressed.connect(func():
			var next_on := not bool(player_active_flags.get(pid_cap, true))
			player_active_flags[pid_cap] = next_on
			ai_toggle.text = ("P%d: ON" % pid_cap) if next_on else ("P%d: OFF" % pid_cap)
			_style_sp_text_btn.call(ai_toggle, sp_green_col if next_on else sp_off_col, sp_gold_col, 18 if is_compact else 21, true)
		)
		opp_row.add_child(ai_toggle)
		ai_toggles.append(ai_toggle)

	populate_all_dropdowns.call()
	_update_cmd_preview.call()

	import_btn.pressed.connect(func():
		var url := url_input.text.strip_edges()
		if not url.is_empty():
			import_deck_from_url_multi(url, url_input, import_btn, func():
				populate_all_dropdowns.call()
				_update_cmd_preview.call()
			)
	)

	bulk_btn.pressed.connect(func():
		if _bulk_import_active:
			_bulk_cancel_requested = true
			bulk_btn.disabled = true
			bulk_btn.text = "STOPPING..."
			return
		var uname := user_input.text.strip_edges()
		if uname.is_empty():
			bulk_status_vbox.visible = true
			bulk_progress.visible = false
			bulk_status_lbl.text = "Enter an Archidekt or Moxfield username first."
			bulk_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.30, 1.0))
			return
		var site_name := site_opt.get_item_text(site_opt.selected)
		import_user_commander_decks(site_name, uname, bulk_btn, bulk_status_vbox, bulk_progress, bulk_status_lbl, func():
			populate_all_dropdowns.call()
			_update_cmd_preview.call()
		)
	)

	# Bottom Center: START GAME
	var sp_start_center := CenterContainer.new()
	sp_root_vbox.add_child(sp_start_center)

	var load_btn := Button.new()
	load_btn.text = "START GAME"
	load_btn.custom_minimum_size = Vector2(260, 52)
	_style_sp_text_btn.call(load_btn, sp_green_col, Color(0.98, 0.92, 0.58, 1.0), 24 if is_compact else 32, true)
	sp_start_center.add_child(load_btn)

	# Explicit D-Pad / Keyboard Focus Graph for Single Player Screen
	sp_back_btn.focus_neighbor_bottom = prev_btn.get_path()
	prev_btn.focus_neighbor_top = sp_back_btn.get_path()
	option_btn.focus_neighbor_top = sp_back_btn.get_path()
	next_btn.focus_neighbor_top = sp_back_btn.get_path()
	rand_p1_btn.focus_neighbor_top = sp_back_btn.get_path()
	prev_btn.focus_neighbor_bottom = sleeve_btn.get_path()
	option_btn.focus_neighbor_bottom = sleeve_btn.get_path()
	next_btn.focus_neighbor_bottom = mat_btn.get_path()
	rand_p1_btn.focus_neighbor_bottom = mat_btn.get_path()
	sleeve_btn.focus_neighbor_top = option_btn.get_path()
	mat_btn.focus_neighbor_top = option_btn.get_path()
	sleeve_btn.focus_neighbor_bottom = slv_pick_btn.get_path()
	mat_btn.focus_neighbor_bottom = mat_pick_btn.get_path()
	slv_prev.focus_neighbor_bottom = ai_toggles[0].get_path()
	slv_pick_btn.focus_neighbor_bottom = ai_toggles[0].get_path()
	slv_next.focus_neighbor_bottom = ai_toggles[1].get_path()
	mat_prev.focus_neighbor_bottom = ai_toggles[1].get_path()
	mat_pick_btn.focus_neighbor_bottom = ai_toggles[2].get_path()
	mat_next.focus_neighbor_bottom = ai_toggles[2].get_path()
	for tog_b in ai_toggles:
		tog_b.focus_neighbor_top = slv_pick_btn.get_path()
		tog_b.focus_neighbor_bottom = load_btn.get_path()
	load_btn.focus_neighbor_top = ai_toggles[1].get_path()

	load_btn.pressed.connect(func():
		var cache := _load_deck_cache()
		var cache_keys := cache.keys()
		if cache_keys.is_empty():
			if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
				engine.hud_manager.show_toast("Import at least one deck in Deck Management first!", Color(0.95, 0.45, 0.35, 1.0))
			return
		var selections := {}
		var opt1: HUDManager.ScrollableSelectButton = player_dropdowns[1]
		selections[1] = opt1.get_item_metadata(opt1.selected) if opt1.get_item_count() > 0 and opt1.selected >= 0 else opt1.get_item_metadata(0)
		var ai_pool := cache_keys.duplicate()
		ai_pool.erase(selections[1])
		if ai_pool.is_empty():
			ai_pool = cache_keys.duplicate()
		ai_pool.shuffle()
		var ai_idx := 0
		var inactive_pids: Array[int] = []
		for i in [2, 3, 4]:
			if not bool(player_active_flags.get(i, true)):
				inactive_pids.append(i)
				continue
			selections[i] = ai_pool[ai_idx % ai_pool.size()]
			ai_idx += 1
		var active_ai_pids: Array[int] = []
		for i in [2, 3, 4]:
			if bool(player_active_flags.get(i, true)):
				active_ai_pids.append(i)
		if engine.has_method("assign_random_ai_cosmetics"):
			engine.assign_random_ai_cosmetics(active_ai_pids)
		if engine.has_method("set_inactive_players"):
			engine.set_inactive_players(inactive_pids)
		engine.set_meta("selected_deck_keys", selections.duplicate())
		canvas.queue_free()
		load_and_spawn_all_decks(selections)
	)

	# --- Tab Switching Logic (Default to Player Setup if decks already cached, else Deck Library) ---
	var _switch_tab := func(tab_idx: int):
		page_library.visible = (tab_idx == 0)
		page_table.visible = (tab_idx == 1)
		page_players.visible = (tab_idx == 2)
		title.text = "DECK MANAGEMENT" if tab_idx == 0 else ("SETTINGS" if tab_idx == 1 else "SINGLE PLAYER SETUP")

	var _current_tab := [0]
	var _nav_tw := [null]
	var _open_setup_tab := func(t_idx: int):
		_current_tab[0] = t_idx
		if _nav_tw[0] != null and (_nav_tw[0] as Tween).is_valid():
			(_nav_tw[0] as Tween).kill()
		var from_splash := splash_center.visible
		var dst: Control = single_player_screen if t_idx == 2 else center_container
		var other: Control = center_container if t_idx == 2 else single_player_screen
		other.visible = false
		other.scale = Vector2.ONE
		other.modulate.a = 1.0
		if t_idx == 2:
			_update_cmd_preview.call()
		else:
			_switch_tab.call(t_idx)
		if from_splash:
			splash_center.pivot_offset = splash_center.size * 0.5
			dst.pivot_offset = dst.size * 0.5
			dst.visible = true
			dst.scale = Vector2(0.86, 0.86)
			dst.modulate.a = 0.0
			var tw := canvas.create_tween().set_parallel(true)
			_nav_tw[0] = tw
			tw.tween_property(splash_center, "scale", Vector2(1.20, 1.20), 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			tw.tween_property(splash_center, "modulate:a", 0.0, 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(dst, "scale", Vector2.ONE, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(dst, "modulate:a", 1.0, 0.54).set_delay(0.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.chain().tween_callback(func():
				splash_center.visible = false
				splash_center.scale = Vector2.ONE
				splash_center.modulate.a = 1.0
			)
		else:
			dst.visible = true
			dst.scale = Vector2.ONE
			dst.modulate.a = 1.0
		if t_idx == 2: load_btn.grab_focus()
		elif t_idx == 0: url_input.grab_focus()
		else: pm_btn.grab_focus()

	var _show_splash := func():
		if _nav_tw[0] != null and (_nav_tw[0] as Tween).is_valid():
			(_nav_tw[0] as Tween).kill()
		var src: Control = single_player_screen if single_player_screen.visible else center_container
		if not src.visible:
			splash_center.visible = true
			splash_center.scale = Vector2.ONE
			splash_center.modulate.a = 1.0
			splash_play_btn.grab_focus()
			return
		src.pivot_offset = src.size * 0.5
		splash_center.pivot_offset = splash_center.size * 0.5
		splash_center.visible = true
		splash_center.scale = Vector2(1.20, 1.20)
		splash_center.modulate.a = 0.0
		var tw := canvas.create_tween().set_parallel(true)
		_nav_tw[0] = tw
		tw.tween_property(src, "scale", Vector2(0.84, 0.84), 0.52).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(src, "modulate:a", 0.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(splash_center, "scale", Vector2.ONE, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(splash_center, "modulate:a", 1.0, 0.54).set_delay(0.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.chain().tween_callback(func():
			src.visible = false
			src.scale = Vector2.ONE
			src.modulate.a = 1.0
		)
		splash_play_btn.grab_focus()

	splash_play_btn.pressed.connect(func():
		_open_setup_tab.call(0 if _load_deck_cache().is_empty() else 2)
	)
	splash_lib_btn.pressed.connect(func(): _open_setup_tab.call(0))
	splash_set_btn.pressed.connect(func(): _open_setup_tab.call(1))
	var _zoom_back_from_mp := func():
		if not is_instance_valid(canvas) or not is_instance_valid(splash_center): return
		if _nav_tw[0] != null and (_nav_tw[0] as Tween).is_valid():
			(_nav_tw[0] as Tween).kill()
		splash_center.pivot_offset = splash_center.size * 0.5
		splash_center.visible = true
		splash_center.scale = Vector2(1.20, 1.20)
		splash_center.modulate.a = 0.0
		var tw := canvas.create_tween().set_parallel(true)
		_nav_tw[0] = tw
		tw.tween_property(splash_center, "scale", Vector2.ONE, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(splash_center, "modulate:a", 1.0, 0.54).set_delay(0.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		splash_play_btn.grab_focus()

	splash_mp_btn.pressed.connect(func():
		if engine.hud_manager and engine.hud_manager.has_method("open_multiplayer_lobby"):
			if _nav_tw[0] != null and (_nav_tw[0] as Tween).is_valid():
				(_nav_tw[0] as Tween).kill()
			splash_center.pivot_offset = splash_center.size * 0.5
			var tw := canvas.create_tween().set_parallel(true)
			_nav_tw[0] = tw
			tw.tween_property(splash_center, "scale", Vector2(1.20, 1.20), 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			tw.tween_property(splash_center, "modulate:a", 0.0, 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.chain().tween_callback(func():
				splash_center.visible = false
				splash_center.scale = Vector2.ONE
				splash_center.modulate.a = 1.0
			)
			engine.hud_manager.open_multiplayer_lobby(_zoom_back_from_mp)
	)
	back_title_btn.pressed.connect(_show_splash)
	sp_back_btn.pressed.connect(_show_splash)

	# Controller LB/RB tab switching & B/Esc back-to-title
	var nav_node := Node.new()
	var nav_script := GDScript.new()
	nav_script.source_code = """extends Node
var on_prev_tab: Callable
var on_next_tab: Callable
var on_back: Callable
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_LEFT_SHOULDER and on_prev_tab.is_valid():
			on_prev_tab.call(); get_viewport().set_input_as_handled()
		elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER and on_next_tab.is_valid():
			on_next_tab.call(); get_viewport().set_input_as_handled()
		elif event.button_index == JOY_BUTTON_B and on_back.is_valid():
			on_back.call(); get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and on_back.is_valid():
		on_back.call(); get_viewport().set_input_as_handled()
"""
	nav_script.reload()
	nav_node.set_script(nav_script)
	nav_node.set("on_prev_tab", func():
		if center_container.visible: _open_setup_tab.call((int(_current_tab[0]) + 2) % 3)
	)
	nav_node.set("on_next_tab", func():
		if center_container.visible: _open_setup_tab.call((int(_current_tab[0]) + 1) % 3)
	)
	nav_node.set("on_back", func():
		if center_container.visible or single_player_screen.visible: _show_splash.call()
	)
	canvas.add_child(nav_node)

	engine.hud_manager.apply_custom_font(canvas)
	if splash_resume_btn != null:
		splash_resume_btn.grab_focus()
	else:
		splash_play_btn.grab_focus()

func import_deck_from_url_multi(url: String, line_edit: LineEdit, import_btn: Button, refresh_callback: Callable) -> void:
	var clean_url := url.strip_edges()
	import_btn.disabled = true
	import_btn.text = "FETCHING..."

	var http := HTTPRequest.new()
	http.use_threads = true
	http.timeout = 15.0
	engine.add_child(http)
	var http_id := http.get_instance_id()
	var headers := [
		"User-Agent: MTGBrawlSim/1.0",
		"Accept: application/json"
	]

	if "archidekt.com/decks/" in clean_url:
		var parts := clean_url.split("archidekt.com/decks/")
		if parts.size() > 1:
			var deck_id := parts[1].split("#")[0].split("?")[0].split("/")[0].strip_edges()
			var api_url := "https://archidekt.com/api/decks/%s/" % deck_id
			http.request_completed.connect(func(res, code, _hdr, body):
				_on_archidekt_loaded_multi(res, code, body, deck_id, line_edit, import_btn, refresh_callback, http_id)
			)
			var err := http.request(api_url, headers)
			if err != OK:
				import_btn.text = "ERR %d" % err
				import_btn.disabled = false
				http.queue_free()
			return

	elif "moxfield.com/decks/" in clean_url:
		var parts := clean_url.split("moxfield.com/decks/")
		if parts.size() > 1:
			var deck_id := parts[1].split("#")[0].split("?")[0].split("/")[0].strip_edges()
			var mox_headers := headers.duplicate()
			var api_url := "https://api2.moxfield.com/v2/decks/all/%s" % deck_id
			http.request_completed.connect(func(res, code, _hdr, body):
				if code == 403:
					# Retry v3 endpoint once in case v2 is rate-limited/blocked
					var req2 := HTTPRequest.new()
					req2.use_threads = true
					req2.timeout = 15.0
					engine.add_child(req2)
					var req2_id := req2.get_instance_id()
					var old_req := instance_from_id(http_id)
					if old_req and is_instance_valid(old_req): old_req.queue_free()
					req2.request_completed.connect(func(r2, c2, _h2, b2):
						_on_moxfield_loaded_multi(r2, c2, b2, deck_id, line_edit, import_btn, refresh_callback, req2_id)
					)
					req2.request("https://api2.moxfield.com/v3/decks/all/%s" % deck_id, mox_headers)
					return
				_on_moxfield_loaded_multi(res, code, body, deck_id, line_edit, import_btn, refresh_callback, http_id)
			)
			var err := http.request(api_url, mox_headers)
			if err != OK:
				import_btn.text = "ERR %d" % err
				import_btn.disabled = false
				http.queue_free()
			return

	elif "\n" in clean_url or clean_url.begins_with("1 ") or clean_url.begins_with("1x "):
		http.queue_free()
		_import_plain_text_decklist(clean_url, line_edit, import_btn, refresh_callback)
		return

	line_edit.text = "Invalid URL or Decklist."
	import_btn.disabled = false
	import_btn.text = "IMPORT"
	http.queue_free()

var _bulk_import_active: bool = false
var _bulk_cancel_requested: bool = false

func _save_deck_entry_with_status(cache_key: String, deck_name: String, commander: String, cards_array: Array, updated_at: String) -> Dictionary:
	if cards_array.is_empty():
		return {"status": "error", "name": ""}
	var deck_hash: String = str((deck_name + "|" + commander + "|" + JSON.stringify(cards_array)).hash())
	var cache := _load_deck_cache()
	var status := "new"
	if cache.has(cache_key) and cache[cache_key] is Dictionary:
		var prev: Dictionary = cache[cache_key]
		var prev_hash := str(prev.get("deck_hash", ""))
		if prev_hash.is_empty():
			prev_hash = str((str(prev.get("deckName", "")) + "|" + str(prev.get("commander", "")) + "|" + JSON.stringify(prev.get("cards", []))).hash())
		status = "unchanged" if prev_hash == deck_hash else "updated"
	cache[cache_key] = {
		"deckName": deck_name,
		"commander": commander,
		"cards": cards_array,
		"updated_at": updated_at,
		"deck_hash": deck_hash
	}
	_save_deck_cache(cache)
	return {"status": status, "name": deck_name}

const ALLOWED_ARCHIDEKT_FORMATS := [3, 17] # 3 = Commander/EDH/cEDH, 17 = Pauper EDH
const ALLOWED_MOXFIELD_FORMATS := ["commander", "cedh", "pauperedh", "pauper_edh", "paupercommander", "pedh"]

func _is_allowed_archidekt_format(data: Dictionary) -> bool:
	var raw_df: Variant = data.get("deckFormat", data.get("format", null))
	if raw_df == null:
		return true
	if raw_df is int or raw_df is float:
		return int(raw_df) in ALLOWED_ARCHIDEKT_FORMATS
	if raw_df is Dictionary:
		var df_id := int((raw_df as Dictionary).get("id", -1))
		if df_id in ALLOWED_ARCHIDEKT_FORMATS:
			return true
		var df_name := str((raw_df as Dictionary).get("name", "")).to_lower()
		return "commander" in df_name or "edh" in df_name or "cedh" in df_name
	var s := str(raw_df).strip_edges().to_lower()
	if s.is_valid_int():
		return s.to_int() in ALLOWED_ARCHIDEKT_FORMATS
	return "commander" in s or "edh" in s or "cedh" in s

func _is_allowed_moxfield_format(data: Dictionary) -> bool:
	var fmt := str(data.get("format", "")).strip_edges().to_lower()
	if fmt.is_empty():
		return true
	return fmt in ALLOWED_MOXFIELD_FORMATS

func _cache_archidekt_deck_dict(deck_id: String, data: Dictionary) -> Dictionary:
	if not _is_allowed_archidekt_format(data):
		return {"status": "unsupported_format", "name": str(data.get("name", "Deck"))}
	var deck_name: String = str(data.get("name", "Archidekt Deck"))
	var updated_at: String = str(data.get("updatedAt", "")).strip_edges()
	var cards_array := []
	var commander := ""
	for item in data.get("cards", []):
		var qty: int = item.get("quantity", 1)
		var c_data: Dictionary = item.get("card", {})
		var oracle: Dictionary = c_data.get("oracleCard", {})
		var c_name: String = oracle.get("name", c_data.get("name", ""))
		if c_name.is_empty(): continue
		if "Commander" in item.get("categories", []):
			commander = c_name if commander.is_empty() else (commander + " | " + c_name)
		var entry := {"name": c_name, "quantity": qty}
		var s_id: String = str(c_data.get("uid", "")).strip_edges()
		var s_set: String = str(c_data.get("edition", {}).get("editioncode", "")).strip_edges().to_lower()
		var s_cn: String = str(c_data.get("collectorNumber", "")).strip_edges()
		if not s_id.is_empty(): entry["scryfall_id"] = s_id
		if not s_set.is_empty(): entry["set"] = s_set
		if not s_cn.is_empty(): entry["collector_number"] = s_cn
		var mod_str: String = str(item.get("modifier", "")).strip_edges().to_lower()
		if "foil" in mod_str or "etched" in mod_str: entry["is_foil"] = true
		cards_array.append(entry)
	return _save_deck_entry_with_status("archidekt_" + deck_id, deck_name, commander, cards_array, updated_at)

func _cache_moxfield_deck_dict(deck_id: String, data: Dictionary) -> Dictionary:
	if not _is_allowed_moxfield_format(data):
		return {"status": "unsupported_format", "name": str(data.get("name", "Deck"))}
	var deck_name: String = str(data.get("name", "Moxfield Deck"))
	var updated_at: String = str(data.get("lastUpdatedAtUtc", "")).strip_edges()
	var cards_array := []
	var commander := ""
	for c_name in data.get("commanders", {}).keys():
		commander = c_name if commander.is_empty() else (commander + " | " + c_name)
		var m_entry: Dictionary = data["commanders"][c_name]
		var m_card: Dictionary = m_entry.get("card", {})
		var entry := {"name": c_name, "quantity": m_entry.get("quantity", 1)}
		var s_id: String = str(m_card.get("scryfall_id", "")).strip_edges()
		var s_set: String = str(m_card.get("set", "")).strip_edges().to_lower()
		var s_cn: String = str(m_card.get("cn", "")).strip_edges()
		if not s_id.is_empty(): entry["scryfall_id"] = s_id
		if not s_set.is_empty(): entry["set"] = s_set
		if not s_cn.is_empty(): entry["collector_number"] = s_cn
		var f_str: String = str(m_entry.get("finish", "")).strip_edges().to_lower()
		if f_str == "foil" or f_str == "etched": entry["is_foil"] = true
		cards_array.append(entry)
	for c_name in data.get("mainboard", {}).keys():
		var m_entry: Dictionary = data["mainboard"][c_name]
		var m_card: Dictionary = m_entry.get("card", {})
		var entry := {"name": c_name, "quantity": m_entry.get("quantity", 1)}
		var s_id: String = str(m_card.get("scryfall_id", "")).strip_edges()
		var s_set: String = str(m_card.get("set", "")).strip_edges().to_lower()
		var s_cn: String = str(m_card.get("cn", "")).strip_edges()
		if not s_id.is_empty(): entry["scryfall_id"] = s_id
		if not s_set.is_empty(): entry["set"] = s_set
		if not s_cn.is_empty(): entry["collector_number"] = s_cn
		var f_str: String = str(m_entry.get("finish", "")).strip_edges().to_lower()
		if f_str == "foil" or f_str == "etched": entry["is_foil"] = true
		cards_array.append(entry)
	return _save_deck_entry_with_status("moxfield_" + deck_id, deck_name, commander, cards_array, updated_at)

func _http_get_json(url: String, headers: Array, status_lbl: Label = null) -> Dictionary:
	var backoff := [2.5, 5.0, 8.0]
	for attempt in range(4):
		if _bulk_cancel_requested:
			return {"ok": false, "code": 0, "err": ERR_SKIP, "data": null}
		var http := HTTPRequest.new()
		http.use_threads = true
		http.timeout = 20.0
		engine.add_child(http)
		var err := http.request(url, headers)
		if err != OK:
			http.queue_free()
			return {"ok": false, "code": 0, "err": err, "data": null}
		var res_arr: Array = await http.request_completed
		if is_instance_valid(http):
			http.queue_free()
		var res: int = int(res_arr[0])
		var code: int = int(res_arr[1])
		var resp_headers: PackedStringArray = res_arr[2]
		var body: PackedByteArray = res_arr[3]
		if code == 429 and attempt < backoff.size():
			var wait_s: float = float(backoff[attempt])
			for h in resp_headers:
				var hl := h.to_lower()
				if hl.begins_with("retry-after:"):
					var ra := h.split(":", false, 1)
					if ra.size() > 1 and ra[1].strip_edges().is_valid_float():
						wait_s = clampf(ra[1].strip_edges().to_float(), 1.5, 15.0)
			if status_lbl != null and is_instance_valid(status_lbl):
				status_lbl.text = "Rate-limited (HTTP 429) — retrying in %.1fs..." % wait_s
			await engine.get_tree().create_timer(wait_s).timeout
			continue
		if res != HTTPRequest.RESULT_SUCCESS or code != 200:
			return {"ok": false, "code": code, "err": res, "data": null}
		var json := JSON.new()
		if json.parse(body.get_string_from_utf8()) == OK:
			return {"ok": true, "code": code, "err": OK, "data": json.get_data()}
		return {"ok": false, "code": code, "err": ERR_PARSE_ERROR, "data": null}
	return {"ok": false, "code": 429, "err": HTTPRequest.RESULT_SUCCESS, "data": null}

func _http_get_text(url: String, headers: Array, status_lbl: Label = null) -> Dictionary:
	var backoff := [2.5, 5.0, 8.0]
	for attempt in range(4):
		if _bulk_cancel_requested:
			return {"ok": false, "code": 0, "text": ""}
		var http := HTTPRequest.new()
		http.use_threads = true
		http.timeout = 20.0
		engine.add_child(http)
		var err := http.request(url, headers)
		if err != OK:
			http.queue_free()
			return {"ok": false, "code": 0, "text": ""}
		var res_arr: Array = await http.request_completed
		if is_instance_valid(http):
			http.queue_free()
		var res: int = int(res_arr[0])
		var code: int = int(res_arr[1])
		var body: PackedByteArray = res_arr[3]
		if code == 429 and attempt < backoff.size():
			var wait_s: float = float(backoff[attempt])
			if status_lbl != null and is_instance_valid(status_lbl):
				status_lbl.text = "Rate-limited (HTTP 429) — retrying in %.1fs..." % wait_s
			await engine.get_tree().create_timer(wait_s).timeout
			continue
		if res != HTTPRequest.RESULT_SUCCESS or code != 200:
			return {"ok": false, "code": code, "text": ""}
		return {"ok": true, "code": code, "text": body.get_string_from_utf8()}
	return {"ok": false, "code": 429, "text": ""}

func import_user_commander_decks(site: String, username: String, bulk_btn: Button, status_vbox: Control, progress_bar: ProgressBar, status_lbl: Label, refresh_callback: Callable) -> void:
	_bulk_import_active = true
	_bulk_cancel_requested = false
	bulk_btn.text = "CANCEL"
	bulk_btn.disabled = false
	status_vbox.visible = true
	progress_bar.visible = true
	progress_bar.min_value = 0.0
	progress_bar.max_value = 100.0
	progress_bar.value = 0.0
	status_lbl.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0, 1.0))
	status_lbl.text = "Fetching Commander deck list for %s on %s..." % [username, site]

	var headers := ["User-Agent: MTGBrawlSim/1.0", "Accept: application/json"]
	var deck_queue: Array = []
	var skipped_format_count: int = 0
	var list_err_code: int = 0
	var is_arch := (site.to_lower() == "archidekt")
	var arch_base := "https://archidekt.com/api/decks/v3/"
	var page := 1
	var seen_ids := {}

	while not _bulk_cancel_requested and page <= 25:
		if not is_instance_valid(status_lbl):
			_bulk_import_active = false
			return
		var list_url := ""
		if is_arch:
			list_url = "%s?ownerUsername=%s&pageSize=100&page=%d" % [arch_base, username.uri_encode(), page]
		else:
			list_url = "https://api2.moxfield.com/v2/decks/search-sfw?authorUserNames=%s&pageNumber=%d&pageSize=50" % [username.uri_encode(), page]
		var resp: Dictionary = await _http_get_json(list_url, headers, status_lbl)
		if not is_arch and (not bool(resp.get("ok", false)) or not (resp.get("data") is Dictionary)) and int(resp.get("code", 0)) in [403, 404]:
			var alt_mox_url := "https://api2.moxfield.com/v2/users/%s/decks?pageNumber=%d&pageSize=50" % [username.uri_encode(), page]
			resp = await _http_get_json(alt_mox_url, headers, status_lbl)
		if not bool(resp.get("ok", false)) or not (resp.get("data") is Dictionary):
			list_err_code = int(resp.get("code", 0))
			break
		var d: Dictionary = resp["data"]
		if is_arch:
			var results: Array = d.get("results", [])
			for item in results:
				if item is Dictionary and item.has("id"):
					var did := str(int(item["id"]))
					if seen_ids.has(did): continue
					seen_ids[did] = true
					if _is_allowed_archidekt_format(item):
						deck_queue.append({"id": did, "name": str(item.get("name", "Archidekt Deck")), "updated_at": str(item.get("updatedAt", "")).strip_edges()})
					else:
						skipped_format_count += 1
			var tot_pages_a: int = int(d.get("totalPages", 1))
			if is_instance_valid(status_lbl):
				status_lbl.text = "Found %d Commander deck(s) (page %d/%d)..." % [deck_queue.size(), page, maxi(1, tot_pages_a)]
			if results.is_empty() or (d.has("totalPages") and page >= tot_pages_a) or (not d.has("totalPages") and d.get("next", null) == null):
				break
		else:
			var results: Array = d.get("data", [])
			for item in results:
				if item is Dictionary and item.has("publicId"):
					if _is_allowed_moxfield_format(item):
						deck_queue.append({"id": str(item["publicId"]), "name": str(item.get("name", "Moxfield Deck")), "updated_at": str(item.get("lastUpdatedAtUtc", "")).strip_edges()})
					else:
						skipped_format_count += 1
			var tot_pages: int = int(d.get("totalPages", 1))
			if is_instance_valid(status_lbl):
				status_lbl.text = "Found %d Commander deck(s) (page %d/%d)..." % [deck_queue.size(), page, maxi(1, tot_pages)]
			if page >= tot_pages or results.is_empty():
				break
		page += 1
		await engine.get_tree().create_timer(1.1).timeout

	if _bulk_cancel_requested:
		_bulk_import_active = false
		if is_instance_valid(bulk_btn):
			bulk_btn.text = "IMPORT ALL"
			bulk_btn.disabled = false
		if is_instance_valid(status_lbl):
			status_lbl.text = "Import cancelled."
			status_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.30, 1.0))
		return

	if deck_queue.is_empty():
		_bulk_import_active = false
		if is_instance_valid(bulk_btn):
			bulk_btn.text = "IMPORT ALL"
			bulk_btn.disabled = false
		if is_instance_valid(progress_bar):
			progress_bar.visible = false
		if is_instance_valid(status_lbl):
			if list_err_code == 403:
				status_lbl.text = "%s returned HTTP 403 (blocked/rate-limited). Try single deck URLs." % site
			elif list_err_code != 0:
				status_lbl.text = "Could not fetch %s decks (HTTP %d)." % [site, list_err_code]
			else:
				status_lbl.text = "No public Commander decks found for '%s' on %s." % [username, site]
			status_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.30, 1.0))
		return

	if is_instance_valid(progress_bar):
		progress_bar.max_value = float(deck_queue.size())
		progress_bar.value = 0.0

	var new_count := 0
	var updated_count := 0
	var unchanged_count := 0
	var failed_count := 0
	var existing_cache := _load_deck_cache()
	for i in range(deck_queue.size()):
		if _bulk_cancel_requested or not is_instance_valid(status_lbl):
			break
		var entry: Dictionary = deck_queue[i]
		var d_id: String = str(entry["id"])
		var d_name: String = str(entry["name"])
		var d_upd: String = str(entry.get("updated_at", ""))
		var cache_key: String = ("archidekt_" if is_arch else "moxfield_") + d_id
		var existing_entry: Variant = existing_cache.get(cache_key, null)
		if existing_entry is Dictionary and not d_upd.is_empty() and str(existing_entry.get("updated_at", "")) == d_upd:
			unchanged_count += 1
			status_lbl.text = "Up to date (%d/%d): %s" % [i + 1, deck_queue.size(), d_name]
			if is_instance_valid(progress_bar):
				progress_bar.value = float(i + 1)
			continue

		status_lbl.text = "Importing %d/%d: %s..." % [i + 1, deck_queue.size(), d_name]

		var res_info := {"status": "error", "name": ""}
		if is_arch:
			var d_resp: Dictionary = await _http_get_json("https://archidekt.com/api/decks/%s/" % d_id, headers, status_lbl)
			if bool(d_resp.get("ok", false)) and d_resp.get("data") is Dictionary:
				res_info = _cache_archidekt_deck_dict(d_id, d_resp["data"])
		else:
			var d_resp: Dictionary = await _http_get_json("https://api2.moxfield.com/v2/decks/all/%s" % d_id, headers, status_lbl)
			if not bool(d_resp.get("ok", false)) and int(d_resp.get("code", 0)) == 403:
				d_resp = await _http_get_json("https://api2.moxfield.com/v3/decks/all/%s" % d_id, headers, status_lbl)
			if bool(d_resp.get("ok", false)) and d_resp.get("data") is Dictionary:
				res_info = _cache_moxfield_deck_dict(d_id, d_resp["data"])

		var st := str(res_info.get("status", "error"))
		if st == "new":
			new_count += 1
			if refresh_callback.is_valid(): refresh_callback.call()
		elif st == "updated":
			updated_count += 1
			if refresh_callback.is_valid(): refresh_callback.call()
		elif st == "unchanged":
			unchanged_count += 1
		elif st == "unsupported_format":
			skipped_format_count += 1
		else:
			failed_count += 1
		if is_instance_valid(progress_bar):
			progress_bar.value = float(i + 1)
		if i + 1 < deck_queue.size() and not _bulk_cancel_requested:
			await engine.get_tree().create_timer(1.1).timeout

	_bulk_import_active = false
	if is_instance_valid(bulk_btn):
		bulk_btn.text = "IMPORT ALL"
		bulk_btn.disabled = false
	if is_instance_valid(status_lbl):
		var total_ok := new_count + updated_count + unchanged_count
		if _bulk_cancel_requested:
			status_lbl.text = "Cancelled. %d new, %d updated, %d unchanged." % [new_count, updated_count, unchanged_count]
			status_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.30, 1.0))
		else:
			var extra_notes: Array[String] = []
			if skipped_format_count > 0: extra_notes.append("%d non-EDH/cEDH/PEDH skipped" % skipped_format_count)
			if failed_count > 0: extra_notes.append("%d failed" % failed_count)
			var extra_str := (" (" + ", ".join(extra_notes) + ")") if not extra_notes.is_empty() else ""
			status_lbl.text = "Done for %s! %d new, %d updated, %d up-to-date%s." % [username, new_count, updated_count, unchanged_count, extra_str]
			status_lbl.add_theme_color_override("font_color", Color(0.45, 0.92, 0.55, 1.0) if total_ok > 0 else Color(1.0, 0.72, 0.30, 1.0))

func _on_archidekt_loaded_multi(res: int, code: int, body: PackedByteArray, deck_id: String, line_edit: LineEdit, import_btn: Button, refresh_callback: Callable, http_id: int) -> void:
	var req := instance_from_id(http_id)
	if req and is_instance_valid(req): req.queue_free()
	if res != HTTPRequest.RESULT_SUCCESS or code != 200:
		if is_instance_valid(import_btn):
			import_btn.text = "NO NET/PERM" if code == 0 else ("ERR %d" % code)
			import_btn.disabled = false
		return

	var json := JSON.new()
	var st_a := ""
	if json.parse(body.get_string_from_utf8()) == OK and json.get_data() is Dictionary:
		var res_a := _cache_archidekt_deck_dict(deck_id, json.get_data())
		st_a = str(res_a.get("status", ""))
		if refresh_callback.is_valid(): refresh_callback.call()
		if is_instance_valid(line_edit): line_edit.text = ""
	else:
		if is_instance_valid(import_btn):
			import_btn.text = "BAD JSON"
			import_btn.disabled = false
		return

	if is_instance_valid(import_btn):
		import_btn.text = "NOT EDH/PEDH" if st_a == "unsupported_format" else ("UPDATED" if st_a == "updated" else ("UP TO DATE" if st_a == "unchanged" else "IMPORT"))
		import_btn.disabled = false

func _on_moxfield_loaded_multi(res: int, code: int, body: PackedByteArray, deck_id: String, line_edit: LineEdit, import_btn: Button, refresh_callback: Callable, http_id: int) -> void:
	var req := instance_from_id(http_id)
	if req and is_instance_valid(req): req.queue_free()
	if res != HTTPRequest.RESULT_SUCCESS or code != 200:
		if is_instance_valid(import_btn):
			import_btn.text = "NO NET/PERM" if code == 0 else ("ERR %d" % code)
			import_btn.disabled = false
		return

	var json := JSON.new()
	var st_m := ""
	if json.parse(body.get_string_from_utf8()) == OK and json.get_data() is Dictionary:
		var res_m := _cache_moxfield_deck_dict(deck_id, json.get_data())
		st_m = str(res_m.get("status", ""))
		if refresh_callback.is_valid(): refresh_callback.call()
		if is_instance_valid(line_edit): line_edit.text = ""
	else:
		if is_instance_valid(import_btn):
			import_btn.text = "BAD JSON"
			import_btn.disabled = false
		return

	if is_instance_valid(import_btn):
		import_btn.text = "NOT EDH/PEDH" if st_m == "unsupported_format" else ("UPDATED" if st_m == "updated" else ("UP TO DATE" if st_m == "unchanged" else "IMPORT"))
		import_btn.disabled = false

func load_and_spawn_all_decks(selections: Dictionary) -> void:
	engine.hud_manager.show_loading_screen("Loading all player decks...")
	engine.hud_manager.setup_phase_hud()

	var cache := _load_deck_cache()
	_pending_deck_loads = 0
	for pid in selections.keys():
		if cache.has(selections[pid]):
			_pending_deck_loads += 1
	_total_deck_loads = _pending_deck_loads

	if _pending_deck_loads == 0:
		engine.hud_manager.hide_loading_screen()
		return

	for pid in selections.keys():
		var chosen_key: String = selections[pid]
		if not cache.has(chosen_key): continue

		var deck_info: Dictionary = cache[chosen_key]
		var live_deck_data := {}
		if deck_info.has("cards"):
			live_deck_data = deck_info
		else:
			var json_path: String = deck_info.get("json_path", "")
			if not json_path.is_empty() and FileAccess.file_exists(json_path):
				var file := FileAccess.open(json_path, FileAccess.READ)
				var json := JSON.new()
				if json.parse(file.get_as_text()) == OK:
					live_deck_data = json.get_data()

		var cards_array: Array = live_deck_data.get("cards", [])
		var designated_commander := str(deck_info.get("commander", live_deck_data.get("commander", ""))).strip_edges()

		var raw_card_reqs: Array = []
		for item in cards_array:
			var c_name := ""
			var qty := 1
			var s_id := ""
			var s_set := ""
			var s_cn := ""
			var is_foil := false
			if item is Dictionary:
				if item.has("card"):
					var c_node: Dictionary = item.get("card", {})
					var o_node: Dictionary = c_node.get("oracleCard", {})
					c_name = o_node.get("name", c_node.get("name", ""))
					s_id = str(c_node.get("uid", c_node.get("scryfall_id", ""))).strip_edges()
					s_set = str(c_node.get("edition", {}).get("editioncode", c_node.get("set", ""))).strip_edges().to_lower()
					s_cn = str(c_node.get("collectorNumber", c_node.get("cn", ""))).strip_edges()
					var mod_s: String = str(item.get("modifier", item.get("finish", ""))).strip_edges().to_lower()
					is_foil = bool(item.get("is_foil", false)) or ("foil" in mod_s) or ("etched" in mod_s)
				else:
					c_name = str(item.get("name", ""))
					s_id = str(item.get("scryfall_id", "")).strip_edges()
					s_set = str(item.get("set", "")).strip_edges().to_lower()
					s_cn = str(item.get("collector_number", "")).strip_edges()
					is_foil = bool(item.get("is_foil", false))
				qty = int(item.get("quantity", 1))

			if not c_name.is_empty():
				var req_obj := {"name": c_name, "scryfall_id": s_id, "set": s_set, "collector_number": s_cn, "is_foil": is_foil}
				for q in range(qty): raw_card_reqs.append(req_obj)

		var scryfall_service := ScryfallService.new()
		engine.add_child(scryfall_service)
		var svc_id := scryfall_service.get_instance_id()

		scryfall_service.fetch_batch_metadata(raw_card_reqs, func(metadata_map: Dictionary):
			var svc := instance_from_id(svc_id)
			if svc and is_instance_valid(svc): svc.queue_free()
			var built_cards := []
			for req_obj in raw_card_reqs:
				var c_name: String = str(req_obj.get("name", ""))
				var s_id: String = str(req_obj.get("scryfall_id", ""))
				var s_set: String = str(req_obj.get("set", ""))
				var s_cn: String = str(req_obj.get("collector_number", ""))
				var matched: Variant = null
				if not s_id.is_empty() and metadata_map.has("id:" + s_id):
					matched = metadata_map["id:" + s_id]
				elif not s_set.is_empty() and not s_cn.is_empty() and metadata_map.has("set:" + s_set + "|" + s_cn):
					matched = metadata_map["set:" + s_set + "|" + s_cn]
				elif metadata_map.has(c_name):
					matched = metadata_map[c_name]
				var card_d: Dictionary = matched.duplicate() if matched is Dictionary else {"name": c_name, "type_line": "Card", "image_url": ""}
				if bool(req_obj.get("is_foil", false)):
					card_d["is_foil"] = true
				built_cards.append(card_d)

			process_player_deck(pid, deck_info, built_cards, designated_commander)
			_pending_deck_loads -= 1
			var progress := float(_total_deck_loads - _pending_deck_loads) / float(max(1, _total_deck_loads)) * 100.0
			engine.hud_manager.update_loading_progress(progress, "Loaded Player %d deck..." % pid)
			if _pending_deck_loads <= 0:
				engine.hud_manager.hide_loading_screen()
				if engine.has_method("play_room_entry_transition"):
					engine.play_room_entry_transition()
				if engine.sound_manager and engine.sound_manager.has_method("start_game_playlist"):
					engine.sound_manager.start_game_playlist()
				if engine.has_method("start_first_player_decision"):
					engine.start_first_player_decision()
				else:
					engine.start_mulligan_phase()
		)

func process_player_deck(pid: int, _deck_info: Dictionary, cards_array: Array, raw_commander_str: String) -> void:
	var target_commanders: Array[String] = []
	for part in raw_commander_str.split("|"):
		var clean_p := part.strip_edges().to_lower()
		if not clean_p.is_empty(): target_commanders.append(clean_p)

	var extracted_commanders := []
	var matched_cmd_names: Array[String] = []
	var remaining_cards := []

	for card_data in cards_array:
		var c_name_check := str(card_data.get("name", "")).strip_edges().to_lower()
		if c_name_check in target_commanders and not (c_name_check in matched_cmd_names):
			extracted_commanders.append(card_data)
			matched_cmd_names.append(c_name_check)
		else:
			remaining_cards.append(card_data)

	if extracted_commanders.is_empty() and not cards_array.is_empty():
		extracted_commanders.append(cards_array[0])
		remaining_cards = cards_array.slice(1)

	var first_names: Array[String] = []
	for cmd_d in extracted_commanders:
		var full_n := str(cmd_d.get("name", "")).split(" // ")[0].strip_edges()
		var words := full_n.split(" ")
		if words.size() > 0:
			var fn := words[0].trim_suffix(",")
			if fn.to_lower() == "the" and words.size() > 1:
				fn = "The " + words[1].trim_suffix(",")
			first_names.append(fn)
	if not first_names.is_empty():
		engine.player_display_names[pid] = " & ".join(first_names)
		engine.hud_manager.refresh_player_names()

	var sleeve_tex: Texture2D = engine.get_player_sleeve_texture(pid) if engine.has_method("get_player_sleeve_texture") else null
	var station_data: Dictionary = engine.player_stations[pid]
	var cmd_anchor: Node3D = engine.command_zone_anchor if pid == engine.local_player_id else station_data["command_zone"]
	var lib_anchor: Node3D = engine.library_anchor if pid == engine.local_player_id else station_data["library"]
	var hand_cont: Node3D = engine.hand_container if pid == engine.local_player_id else station_data["hand_container"]

	for i in range(extracted_commanders.size()):
		var cmd_data: Dictionary = extracted_commanders[i]
		var cmd_card: Node3D = engine._instantiate_card()
		cmd_card.card_data = cmd_data
		cmd_card.set_meta("owner_id", pid)
		cmd_card.set_meta("is_commander", true)
		if sleeve_tex and cmd_card.has_method("set_sleeve_texture"): cmd_card.set_sleeve_texture(sleeve_tex)
		engine.connect_card_signals(cmd_card)
		cmd_anchor.add_child(cmd_card)
		cmd_card.position = Vector3(i * 0.7, 0.0, 0.0)
		cmd_card.rotation = Vector3.ZERO

		if cmd_card.has_method("make_active"): cmd_card.make_active(cmd_data)
		if pid == engine.local_player_id:
			engine.command_zone_cards.append(cmd_card)
			engine.commander_cast_counts[cmd_card] = 0

		engine.player_command_zones[pid].append(cmd_card)

	if pid == engine.local_player_id:
		engine.zone_manager.update_commander_tax_counter()

	var shuffled := remaining_cards.duplicate()
	shuffled.shuffle()
	var hand_size: int = min(7, shuffled.size())

	for i in range(hand_size):
		var card_inst: Node3D = engine._instantiate_card()
		card_inst.card_data = shuffled[i]
		card_inst.set_meta("owner_id", pid)
		if sleeve_tex and card_inst.has_method("set_sleeve_texture"): card_inst.set_sleeve_texture(sleeve_tex)
		engine.connect_card_signals(card_inst)
		hand_cont.add_child(card_inst)
		if pid == engine.local_player_id:
			card_inst.setup(shuffled[i])
			engine.hand_cards.append(card_inst)
		else:
			card_inst.setup_library()
		engine.player_hands[pid].append(card_inst)

	if pid == engine.local_player_id:
		engine.zone_manager.update_hand_positions(false)
	else:
		if engine.ai_controller and engine.ai_controller.has_method("perform_ai_mulligan"):
			engine.ai_controller.perform_ai_mulligan(pid, shuffled, hand_size, sleeve_tex, hand_cont)
		engine.zone_manager.update_opponent_hand_positions(pid, false)

	var lib_cards := shuffled.slice(hand_size)
	for i in range(lib_cards.size()):
		var card_inst: Node3D = engine._instantiate_card()
		card_inst.card_data = lib_cards[i]
		card_inst.set_meta("owner_id", pid)
		if sleeve_tex and card_inst.has_method("set_sleeve_texture"): card_inst.set_sleeve_texture(sleeve_tex)
		engine.connect_card_signals(card_inst)
		lib_anchor.add_child(card_inst)
		var lj: Dictionary = engine.zone_manager._get_card_jitter(card_inst) if engine.zone_manager else {"dx": 0.0, "dz": 0.0, "dyaw": 0.0}
		card_inst.position = Vector3(float(lj["dx"]) * 0.6, i * engine.card_thickness, float(lj["dz"]) * 0.6)
		card_inst.rotation.y = float(lj["dyaw"]) * 0.9
		card_inst.rotation = Vector3.ZERO
		card_inst.setup_library()

		if pid == engine.local_player_id: engine.library_stack.append(card_inst)
		engine.player_libraries[pid].append(card_inst)

	engine.zone_manager.update_zone_counters()
	_enqueue_deck_prefetch(cards_array)

func _enqueue_deck_prefetch(cards_array: Array) -> void:
	for c in cards_array:
		if not (c is Dictionary): continue
		var urls: Array[String] = []
		var u0 := str(c.get("image_url", ""))
		if not u0.is_empty(): urls.append(u0)
		if c.get("card_faces") is Array:
			for f in c["card_faces"]:
				if f is Dictionary:
					var fu := str(f.get("image_url", ""))
					if fu.is_empty() and f.get("image_uris") is Dictionary:
						fu = str(f["image_uris"].get("normal", f["image_uris"].get("small", "")))
					if not fu.is_empty(): urls.append(fu)
		for u in urls:
			if CardManager.get_cached_image_texture(u) == null and not (u in _prefetch_urls):
				_prefetch_urls.append(u)
				_prefetch_total += 1
	if engine and engine.hud_manager and engine.hud_manager.has_method("update_prefetch_progress"):
		engine.hud_manager.update_prefetch_progress(_prefetch_done, _prefetch_total)
	_pump_prefetch_queue()

func _pump_prefetch_queue() -> void:
	while _prefetch_in_flight < 4 and not _prefetch_urls.is_empty():
		var url: String = _prefetch_urls.pop_front()
		if CardManager.get_cached_image_texture(url) != null:
			continue
		_prefetch_in_flight += 1
		var http := HTTPRequest.new()
		add_child(http)
		var req_id := http.get_instance_id()
		http.request_completed.connect(func(_res, code, _hdr, body):
			var r := instance_from_id(req_id)
			if r and is_instance_valid(r): r.queue_free()
			_prefetch_in_flight = maxi(0, _prefetch_in_flight - 1)
			_prefetch_done += 1
			if code == 200:
				CardManager.store_image_to_cache(url, body)
			if engine and engine.hud_manager and engine.hud_manager.has_method("update_prefetch_progress"):
				engine.hud_manager.update_prefetch_progress(_prefetch_done, _prefetch_total)
			if _prefetch_urls.is_empty() and _prefetch_in_flight == 0:
				_prefetch_total = 0; _prefetch_done = 0
			_pump_prefetch_queue()
		)
		http.request(url, ["User-Agent: MTGBrawlSim/1.0", "Accept: */*"])


func load_and_spawn_network_decks(seat_decks: Dictionary) -> void:
	var cache := _load_deck_cache()
	var temp_key_map := {}
	for pid in seat_decks.keys():
		var k := "net_seat_%d" % int(pid)
		cache[k] = seat_decks[pid]
		temp_key_map[int(pid)] = k
	_save_deck_cache(cache)
	load_and_spawn_all_decks(temp_key_map)


func _import_plain_text_decklist(raw_text: String, line_edit: LineEdit, import_btn: Button, refresh_callback: Callable) -> void:
	var cards_array := []
	var commander := ""
	var in_cmd_section := false
	var line_rx := MagicRules.rx("^(\\d+)x?\\s+([^(\\r\\n]+?)(?:\\s+\\(([A-Za-z0-9]+)\\)\\s+(\\S+))?(?:\\s+\\*([FE])\\*)?$")
	for raw_line in raw_text.split("\n"):
		var l := raw_line.strip_edges()
		if l.is_empty(): continue
		var lower := l.to_lower()
		if lower.begins_with("commander"):
			in_cmd_section = true
			continue
		if lower.begins_with("deck") or lower.begins_with("mainboard") or lower.begins_with("sideboard"):
			in_cmd_section = false
			continue
		var m := line_rx.search(l)
		if m:
			var qty := m.get_string(1).to_int()
			var c_name := m.get_string(2).strip_edges()
			var s_set := m.get_string(3).strip_edges().to_lower()
			var s_cn := m.get_string(4).strip_edges()
			var foil_tag := m.get_string(5).strip_edges().to_upper()
			var entry := {"name": c_name, "quantity": qty}
			if not s_set.is_empty(): entry["set"] = s_set
			if not s_cn.is_empty(): entry["collector_number"] = s_cn
			if foil_tag == "F" or foil_tag == "E": entry["is_foil"] = true
			cards_array.append(entry)
			if in_cmd_section:
				commander = c_name if commander.is_empty() else (commander + " | " + c_name)
	if cards_array.is_empty():
		if is_instance_valid(import_btn):
			import_btn.text = "EMPTY LIST"
			import_btn.disabled = false
		return
	if commander.is_empty():
		commander = str(cards_array[0].get("name", ""))
	var deck_name := "Imported (%s)" % commander.split(" | ")[0]
	var cache_key := "text_" + str(Time.get_unix_time_from_system())
	var cache := _load_deck_cache()
	var new_deck := {"deckName": deck_name, "commander": commander, "cards": cards_array}
	cache[cache_key] = new_deck
	_save_deck_cache(cache)
	var val_res := validate_commander_deck(new_deck)
	if not bool(val_res.get("valid", true)) and engine and engine.hud_manager and engine.hud_manager.has_method("show_toast"):
		engine.hud_manager.show_toast("Deck Warning: " + str(val_res.get("summary", "")), Color(1.0, 0.72, 0.25, 1.0))
	if refresh_callback.is_valid(): refresh_callback.call()
	if is_instance_valid(line_edit): line_edit.text = ""
	if is_instance_valid(import_btn):
		import_btn.text = "IMPORT"
		import_btn.disabled = false
