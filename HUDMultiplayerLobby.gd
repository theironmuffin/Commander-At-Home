class_name HUDMultiplayerLobby
extends RefCounted

var hud: HUDManager = null
var engine: Node = null

func setup(p_hud: HUDManager) -> void:
	hud = p_hud
	engine = p_hud.engine

func open_multiplayer_lobby(on_close_cb: Callable = Callable()) -> void:
	if hud.lobby_canvas and is_instance_valid(hud.lobby_canvas):
		if hud._mp_closing: return
		hud._mp_closing = true
		var c_ref := hud.lobby_canvas
		hud.lobby_canvas = null
		if hud._mp_on_close_cb.is_valid():
			var cb := hud._mp_on_close_cb
			hud._mp_on_close_cb = Callable()
			cb.call()
		var rm := c_ref.get_node_or_null("MPRootMargin") as Control
		var bg_n := c_ref.get_node_or_null("MPBg") as Control
		var fg_n := c_ref.get_node_or_null("MPFog") as Control
		var tw := c_ref.create_tween().set_parallel(true)
		if rm:
			rm.pivot_offset = rm.size * 0.5
			tw.tween_property(rm, "scale", Vector2(0.84, 0.84), 0.52).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			tw.tween_property(rm, "modulate:a", 0.0, 0.44).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if bg_n:
			tw.tween_property(bg_n, "modulate:a", 0.0, 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if fg_n:
			tw.tween_property(fg_n, "modulate:a", 0.0, 0.44).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.chain().tween_callback(func():
			hud._mp_closing = false
			if is_instance_valid(c_ref): c_ref.queue_free()
		)
		return
	hud._mp_closing = false
	hud._mp_on_close_cb = on_close_cb

	hud.lobby_canvas = CanvasLayer.new()
	hud.lobby_canvas.name = "MultiplayerLobbyUI"
	hud.lobby_canvas.layer = 125
	engine.add_child(hud.lobby_canvas)

	# Full-screen AAA radial navy-to-royal-blue backdrop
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

	var bg := TextureRect.new()
	bg.name = "MPBg"
	bg.texture = grad_tex
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.modulate.a = 0.0
	hud.lobby_canvas.add_child(bg)

	var mp_fog := ColorRect.new()
	mp_fog.name = "MPFog"
	mp_fog.set_anchors_preset(Control.PRESET_FULL_RECT)
	mp_fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mp_fog_shader := Shader.new()
	mp_fog_shader.code = """shader_type canvas_item;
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
	var mp_fog_mat := ShaderMaterial.new()
	mp_fog_mat.shader = mp_fog_shader
	mp_fog.material = mp_fog_mat
	mp_fog.modulate.a = 0.0
	hud.lobby_canvas.add_child(mp_fog)

	var vp_sz := engine.get_viewport().get_visible_rect().size
	var is_compact := vp_sz.x < 820.0 or vp_sz.y < 520.0

	var mp_empty_style := StyleBoxEmpty.new()
	var mp_focus_pill := HUDManager._make_bezier_stylebox(22, 22, 6, 6, Color(1.35, 1.25, 1.05, 1.0))
	var mp_glass_style := HUDManager._make_bezier_stylebox(14, 14, 6, 6)
	var mp_glass_hover := HUDManager._make_bezier_stylebox(14, 14, 6, 6, Color(1.35, 1.40, 1.55, 1.0))

	var mp_gold_col := Color(0.96, 0.88, 0.62, 1.0)
	var mp_bronze_col := Color(0.84, 0.38, 0.12, 1.0)
	var mp_green_col := Color(0.38, 0.78, 0.42, 1.0)
	var mp_sage_col := Color(0.58, 0.86, 0.62, 1.0)
	var mp_del_col := Color(0.90, 0.36, 0.24, 1.0)

	var _style_mp_btn := func(b: Button, norm_col: Color, hov_col: Color, fsize: int):
		b.flat = true
		b.focus_mode = Control.FOCUS_ALL
		b.add_theme_font_size_override("font_size", fsize)
		b.add_theme_color_override("font_color", norm_col)
		b.add_theme_color_override("font_hover_color", hov_col)
		b.add_theme_color_override("font_focus_color", hov_col)
		b.add_theme_color_override("font_pressed_color", hov_col)
		b.add_theme_color_override("font_disabled_color", Color(0.45, 0.48, 0.54, 0.45))
		b.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.48))
		b.add_theme_constant_override("shadow_offset_x", 0)
		b.add_theme_constant_override("shadow_offset_y", 2)
		b.add_theme_constant_override("shadow_outline_size", 2)
		for sk in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(sk, mp_empty_style)
		b.add_theme_stylebox_override("focus", mp_focus_pill)

	var root_margin := MarginContainer.new()
	root_margin.name = "MPRootMargin"
	root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", 18 if is_compact else 44)
	root_margin.add_theme_constant_override("margin_right", 18 if is_compact else 44)
	root_margin.add_theme_constant_override("margin_top", 12 if is_compact else 22)
	root_margin.add_theme_constant_override("margin_bottom", 12 if is_compact else 22)
	hud.lobby_canvas.add_child(root_margin)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 8 if is_compact else 12)
	root_margin.add_child(outer_vbox)

	var nm: NetworkManager = engine.network_manager

	# Header Row: <- Main Menu | MULTIPLAYER | Status
	var hdr_hbox := HBoxContainer.new()
	hdr_hbox.add_theme_constant_override("separation", 10)
	outer_vbox.add_child(hdr_hbox)

	var back_btn := Button.new()
	back_btn.text = "← Main Menu"
	back_btn.custom_minimum_size = Vector2(150, 40)
	_style_mp_btn.call(back_btn, mp_gold_col, mp_bronze_col, 17 if is_compact else 20)
	back_btn.pressed.connect(func(): open_multiplayer_lobby())
	hdr_hbox.add_child(back_btn)

	var title := Label.new()
	title.text = "MULTIPLAYER"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30 if is_compact else 44)
	title.add_theme_color_override("font_color", Color(0.98, 0.89, 0.56, 1.0))
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 4)
	title.add_theme_constant_override("shadow_outline_size", 5)
	hdr_hbox.add_child(title)

	var status_lbl := Label.new()
	status_lbl.text = "Host / Connected" if (nm and nm.is_network_active()) else "Offline"
	status_lbl.custom_minimum_size = Vector2(150, 40)
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_lbl.add_theme_font_size_override("font_size", 13)
	status_lbl.add_theme_color_override("font_color", Color(0.55, 0.90, 1.0, 0.95))
	hdr_hbox.add_child(status_lbl)

	# Room & Identity Strip (One crisp line)
	var room_center := CenterContainer.new()
	outer_vbox.add_child(room_center)

	var room_row := HBoxContainer.new()
	room_row.alignment = BoxContainer.ALIGNMENT_CENTER
	room_row.add_theme_constant_override("separation", 8 if is_compact else 12)
	room_center.add_child(room_row)

	var name_in := LineEdit.new()
	name_in.text = nm.local_display_name if nm else ""
	name_in.placeholder_text = "Your Name"
	name_in.max_length = 20
	name_in.custom_minimum_size = Vector2(120 if is_compact else 170, 38)
	name_in.add_theme_stylebox_override("normal", mp_glass_style)
	name_in.add_theme_stylebox_override("focus", mp_glass_hover)
	name_in.text_changed.connect(func(new_n: String):
		if nm: nm.set_local_display_name(new_n)
	)
	room_row.add_child(name_in)

	var host_room_btn := Button.new()
	host_room_btn.text = "Host Room"
	host_room_btn.custom_minimum_size = Vector2(108, 38)
	_style_mp_btn.call(host_room_btn, mp_green_col, mp_gold_col, 16 if is_compact else 18)
	room_row.add_child(host_room_btn)

	var copy_code_btn := Button.new()
	copy_code_btn.text = ("Copy: " + nm.current_room_code) if (nm and not nm.current_room_code.is_empty()) else "Copy Code"
	copy_code_btn.custom_minimum_size = Vector2(114, 38)
	_style_mp_btn.call(copy_code_btn, mp_gold_col, mp_bronze_col, 15 if is_compact else 17)
	room_row.add_child(copy_code_btn)

	var code_in := LineEdit.new()
	code_in.placeholder_text = "Room Code"
	code_in.max_length = 12
	code_in.custom_minimum_size = Vector2(110 if is_compact else 140, 38)
	code_in.add_theme_stylebox_override("normal", mp_glass_style)
	code_in.add_theme_stylebox_override("focus", mp_glass_hover)
	room_row.add_child(code_in)

	var join_room_btn := Button.new()
	join_room_btn.text = "Join Room"
	join_room_btn.custom_minimum_size = Vector2(104, 38)
	_style_mp_btn.call(join_room_btn, mp_gold_col, mp_bronze_col, 16 if is_compact else 18)
	room_row.add_child(join_room_btn)

	host_room_btn.pressed.connect(func():
		if nm:
			var err := nm.host_room()
			if err == OK:
				copy_code_btn.text = "Copy: " + nm.current_room_code
				DisplayServer.clipboard_set(nm.current_room_code)
				hud.show_toast("Room %s created & copied!" % nm.current_room_code, Color(0.55, 0.92, 0.65, 1.0))
	)
	copy_code_btn.pressed.connect(func():
		if nm and not nm.current_room_code.is_empty():
			DisplayServer.clipboard_set(nm.current_room_code)
			hud.show_toast("Copied Room Code: " + nm.current_room_code, Color(0.55, 0.92, 0.65, 1.0))
	)
	join_room_btn.pressed.connect(func():
		if nm: nm.join_room(code_in.text)
	)

	# Centered Deck Selector Bar
	var deck_center := CenterContainer.new()
	outer_vbox.add_child(deck_center)

	var deck_row := HBoxContainer.new()
	deck_row.alignment = BoxContainer.ALIGNMENT_CENTER
	deck_row.add_theme_constant_override("separation", 10)
	deck_center.add_child(deck_row)

	var d_bal_sp := Control.new(); d_bal_sp.custom_minimum_size = Vector2(90, 42); deck_row.add_child(d_bal_sp)
	var d_prev := Button.new(); d_prev.text = "◀"; d_prev.custom_minimum_size = Vector2(42, 42); _style_mp_btn.call(d_prev, mp_gold_col, mp_bronze_col, 17); deck_row.add_child(d_prev)

	var my_deck_opt := HUDManager.ScrollableSelectButton.new(hud, "CHOOSE YOUR DECK")
	my_deck_opt.show_arrow = false
	my_deck_opt.custom_minimum_size = Vector2(240 if is_compact else 410, 44)
	my_deck_opt.clip_text = false
	my_deck_opt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	my_deck_opt.alignment = HORIZONTAL_ALIGNMENT_CENTER
	my_deck_opt.add_theme_font_size_override("font_size", 14 if is_compact else 17)
	my_deck_opt.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90, 1.0))
	my_deck_opt.add_theme_stylebox_override("normal", mp_glass_style)
	my_deck_opt.add_theme_stylebox_override("hover", mp_glass_hover)
	my_deck_opt.add_theme_stylebox_override("focus", mp_glass_hover)
	var cached_decks: Dictionary = engine.deck_loader._load_deck_cache() if engine.deck_loader else {}
	for dk in DeckLoader.get_sorted_deck_keys(cached_decks):
		my_deck_opt.add_item(str(cached_decks[dk].get("deckName", str(dk))))
		my_deck_opt.set_item_metadata(my_deck_opt.get_item_count() - 1, dk)
	deck_row.add_child(my_deck_opt)

	var d_next := Button.new(); d_next.text = "▶"; d_next.custom_minimum_size = Vector2(42, 42); _style_mp_btn.call(d_next, mp_gold_col, mp_bronze_col, 17); deck_row.add_child(d_next)
	var d_rand := Button.new(); d_rand.text = "Random"; d_rand.custom_minimum_size = Vector2(90, 42); _style_mp_btn.call(d_rand, mp_sage_col, mp_gold_col, 17); deck_row.add_child(d_rand)

	# Main 2-Column Body: Commander Preview (Left) | Sleeve & Playmat + Seats (Right)
	var mp_body_hbox := HBoxContainer.new()
	mp_body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mp_body_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	mp_body_hbox.add_theme_constant_override("separation", 18 if is_compact else 46)
	outer_vbox.add_child(mp_body_hbox)

	var cmd_wrap := CenterContainer.new()
	cmd_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mp_body_hbox.add_child(cmd_wrap)

	var cmd_frame := PanelContainer.new()
	var cmd_fs := StyleBoxFlat.new()
	cmd_fs.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	cmd_fs.set_corner_radius_all(14)
	cmd_fs.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	cmd_fs.shadow_size = 14
	cmd_frame.add_theme_stylebox_override("panel", cmd_fs)
	cmd_wrap.add_child(cmd_frame)

	var mp_cmd_rect := TextureRect.new()
	mp_cmd_rect.custom_minimum_size = Vector2(165 if is_compact else 245, 230 if is_compact else 342)
	mp_cmd_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mp_cmd_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	mp_cmd_rect.texture = Card3D.get_default_card_back_texture()
	HUDManager.apply_rounded_card_shader(mp_cmd_rect)
	cmd_frame.add_child(mp_cmd_rect)

	var _mp_cmd_req_id := [0]
	var _update_mp_cmd_preview := func():
		if not is_instance_valid(my_deck_opt) or my_deck_opt.get_item_count() == 0 or my_deck_opt.selected < 0:
			return
		var sel_k: Variant = my_deck_opt.get_item_metadata(my_deck_opt.selected)
		if sel_k == null or not cached_decks.has(sel_k): return
		var deck_entry: Dictionary = cached_decks[sel_k]
		HUDManager.load_commander_preview_flipper(hud.lobby_canvas, mp_cmd_rect, deck_entry, _mp_cmd_req_id)

	var _auto_sync_mp := func():
		if not nm or not nm.is_network_active():
			return
		if my_deck_opt.get_item_count() > 0 and my_deck_opt.selected >= 0:
			var sel_k = my_deck_opt.get_item_metadata(my_deck_opt.selected)
			if cached_decks.has(sel_k):
				nm.submit_local_deck(cached_decks[sel_k])
		var my_seat: int = nm.get_local_seat_id()
		var slv_p := str(engine.player_sleeves.get(my_seat, engine.player_sleeves.get(1, "")))
		var mat_p := str(engine.player_playmats.get(my_seat, engine.player_playmats.get(1, "")))
		nm.submit_local_cosmetics(slv_p, mat_p)

	d_prev.pressed.connect(func():
		var cnt := my_deck_opt.get_item_count()
		if cnt > 0:
			my_deck_opt.select((my_deck_opt.selected - 1 + cnt) % cnt)
			_update_mp_cmd_preview.call()
			_auto_sync_mp.call()
	)
	d_next.pressed.connect(func():
		var cnt := my_deck_opt.get_item_count()
		if cnt > 0:
			my_deck_opt.select((my_deck_opt.selected + 1) % cnt)
			_update_mp_cmd_preview.call()
			_auto_sync_mp.call()
	)
	d_rand.pressed.connect(func():
		var cnt := my_deck_opt.get_item_count()
		if cnt > 0:
			my_deck_opt.select(randi() % cnt)
			_update_mp_cmd_preview.call()
			_auto_sync_mp.call()
	)
	my_deck_opt.item_selected.connect(func(_idx: int):
		_update_mp_cmd_preview.call()
		_auto_sync_mp.call()
	)

	# Right Column: Sleeve & Playmat + 2x2 Seats Grid
	var mp_right_vbox := VBoxContainer.new()
	mp_right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mp_right_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mp_right_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	mp_right_vbox.add_theme_constant_override("separation", 10 if is_compact else 18)
	mp_body_hbox.add_child(mp_right_vbox)

	var _make_mp_slv_thumb := func(path: String) -> Texture2D:
		if not path.is_empty() and engine.has_method("ensure_builtin_cosmetic_by_path"):
			engine.ensure_builtin_cosmetic_by_path(path)
		if not path.is_empty() and FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img and not img.is_empty():
				img.resize(130, 180, Image.INTERPOLATE_LANCZOS)
				return ImageTexture.create_from_image(img)
		var def_tex: Texture2D = Card3D.get_default_card_back_texture()
		if def_tex != null:
			var def_img := def_tex.get_image()
			if def_img and not def_img.is_empty():
				var dup_img := def_img.duplicate() as Image
				dup_img.resize(130, 180, Image.INTERPOLATE_LANCZOS)
				return ImageTexture.create_from_image(dup_img)
		var fb := Image.create(130, 180, false, Image.FORMAT_RGBA8); fb.fill(Color(0.10, 0.17, 0.34, 1.0))
		return ImageTexture.create_from_image(fb)

	var _make_mp_mat_thumb := func(path: String) -> Texture2D:
		if not path.is_empty() and engine.has_method("ensure_builtin_cosmetic_by_path"):
			engine.ensure_builtin_cosmetic_by_path(path)
		if not path.is_empty() and FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img and not img.is_empty():
				img.resize(240, 140, Image.INTERPOLATE_LANCZOS)
				return ImageTexture.create_from_image(img)
		var def_tex: Texture2D = engine._get_default_player_playmat_texture() if engine.has_method("_get_default_player_playmat_texture") else null
		if def_tex != null:
			var def_img := def_tex.get_image()
			if def_img and not def_img.is_empty():
				var dup_img := def_img.duplicate()
				dup_img.resize(240, 140, Image.INTERPOLATE_LANCZOS)
				return ImageTexture.create_from_image(dup_img)
		var fb := Image.create(240, 140, false, Image.FORMAT_RGBA8); fb.fill(Color(0.11, 0.13, 0.17, 1.0))
		return ImageTexture.create_from_image(fb)

	var art_frame_style := StyleBoxFlat.new()
	art_frame_style.bg_color = Color(0.03, 0.04, 0.06, 0.92); art_frame_style.border_color = Color(0.06, 0.07, 0.10, 0.95)
	art_frame_style.set_border_width_all(3); art_frame_style.set_corner_radius_all(6)
	var art_frame_hover := art_frame_style.duplicate() as StyleBoxFlat
	art_frame_hover.border_color = Color(0.96, 0.84, 0.44, 1.0)

	var my_seat_init: int = nm.get_local_seat_id() if nm else 1
	var cos_row := HBoxContainer.new()
	cos_row.add_theme_constant_override("separation", 18 if is_compact else 38)
	cos_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mp_right_vbox.add_child(cos_row)

	# Sleeve Showcase
	var slv_vbox := VBoxContainer.new(); slv_vbox.add_theme_constant_override("separation", 3); slv_vbox.alignment = BoxContainer.ALIGNMENT_CENTER; cos_row.add_child(slv_vbox)
	var cur_slv_mp := str(engine.player_sleeves.get(my_seat_init, engine.player_sleeves.get(1, "")))
	var mp_slv_btn := Button.new(); mp_slv_btn.text = ""; mp_slv_btn.icon = _make_mp_slv_thumb.call(cur_slv_mp)
	mp_slv_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER; mp_slv_btn.expand_icon = true
	mp_slv_btn.custom_minimum_size = Vector2(82 if is_compact else 112, 114 if is_compact else 156)
	mp_slv_btn.add_theme_stylebox_override("normal", art_frame_style); mp_slv_btn.add_theme_stylebox_override("hover", art_frame_hover); mp_slv_btn.add_theme_stylebox_override("focus", art_frame_hover)
	slv_vbox.add_child(mp_slv_btn)
	var slv_c_row := HBoxContainer.new(); slv_c_row.alignment = BoxContainer.ALIGNMENT_CENTER; slv_c_row.add_theme_constant_override("separation", 4); slv_vbox.add_child(slv_c_row)
	var slv_prev := Button.new(); slv_prev.text = "◀"; slv_prev.custom_minimum_size = Vector2(34, 34); _style_mp_btn.call(slv_prev, mp_gold_col, mp_bronze_col, 13)
	var slv_pick := Button.new(); slv_pick.text = "Sleeve"; slv_pick.custom_minimum_size = Vector2(68, 34); _style_mp_btn.call(slv_pick, mp_gold_col, mp_bronze_col, 14)
	var slv_next := Button.new(); slv_next.text = "▶"; slv_next.custom_minimum_size = Vector2(34, 34); _style_mp_btn.call(slv_next, mp_gold_col, mp_bronze_col, 13)
	slv_c_row.add_child(slv_prev); slv_c_row.add_child(slv_pick); slv_c_row.add_child(slv_next)
	var mp_b_slvs: Array = engine.get_builtin_cosmetics_list("sleeve") if engine.has_method("get_builtin_cosmetics_list") else []
	var slv_paths: Array[String] = [""]; var slv_names: Array[String] = ["Default"]
	for bi in mp_b_slvs: slv_paths.append(str(bi["path"])); slv_names.append(str(bi["name"]))
	var slv_idx := [maxi(0, slv_paths.find(cur_slv_mp))]
	var slv_lbl := Label.new(); slv_lbl.text = slv_names[slv_idx[0]] if cur_slv_mp.is_empty() or slv_paths.find(cur_slv_mp) >= 0 else cur_slv_mp.get_file()
	slv_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; slv_lbl.add_theme_font_size_override("font_size", 11); slv_lbl.add_theme_color_override("font_color", Color(0.75, 0.80, 0.90, 0.85)); slv_vbox.add_child(slv_lbl)
	slv_prev.pressed.connect(func():
		slv_idx[0] = (slv_idx[0] - 1 + slv_paths.size()) % slv_paths.size()
		var p_path := slv_paths[slv_idx[0]]; var my_s: int = nm.get_local_seat_id() if nm else 1
		engine.set_player_sleeve(my_s, p_path); mp_slv_btn.icon = _make_mp_slv_thumb.call(p_path); slv_lbl.text = slv_names[slv_idx[0]]; _auto_sync_mp.call()
	)
	slv_next.pressed.connect(func():
		slv_idx[0] = (slv_idx[0] + 1) % slv_paths.size()
		var p_path := slv_paths[slv_idx[0]]; var my_s: int = nm.get_local_seat_id() if nm else 1
		engine.set_player_sleeve(my_s, p_path); mp_slv_btn.icon = _make_mp_slv_thumb.call(p_path); slv_lbl.text = slv_names[slv_idx[0]]; _auto_sync_mp.call()
	)
	var _pick_mp_slv := func():
		if OS.get_name() == "Android": OS.request_permissions()
		var fd := FileDialog.new(); fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE; fd.access = FileDialog.ACCESS_FILESYSTEM; fd.use_native_dialog = true
		fd.title = "Select Your Custom Sleeve"; fd.add_filter("*.png, *.jpg, *.jpeg, *.webp", "Image Files"); hud.lobby_canvas.add_child(fd)
		fd.file_selected.connect(func(path: String):
			var my_s: int = nm.get_local_seat_id() if nm else 1
			engine.set_player_sleeve(my_s, path); mp_slv_btn.icon = _make_mp_slv_thumb.call(path); slv_lbl.text = path.get_file(); _auto_sync_mp.call(); fd.queue_free()
		)
		fd.canceled.connect(func(): fd.queue_free()); fd.popup_centered(Vector2i(700, 500))
	var _open_mp_slv_gallery := func():
		var my_s: int = nm.get_local_seat_id() if nm else 1
		var c_p := str(engine.player_sleeves.get(my_s, engine.player_sleeves.get(1, "")))
		if engine.has_method("open_cosmetic_gallery_modal"):
			engine.open_cosmetic_gallery_modal(hud.lobby_canvas, "sleeve", c_p, func(sel_path: String, sel_name: String):
				engine.set_player_sleeve(my_s, sel_path); mp_slv_btn.icon = _make_mp_slv_thumb.call(sel_path); slv_lbl.text = sel_name; slv_idx[0] = maxi(0, slv_paths.find(sel_path)); _auto_sync_mp.call()
			, _pick_mp_slv)
		else:
			_pick_mp_slv.call()
	mp_slv_btn.pressed.connect(_open_mp_slv_gallery); slv_pick.pressed.connect(_open_mp_slv_gallery)

	# Playmat Showcase
	var mat_vbox := VBoxContainer.new(); mat_vbox.add_theme_constant_override("separation", 3); mat_vbox.alignment = BoxContainer.ALIGNMENT_CENTER; cos_row.add_child(mat_vbox)
	var cur_mat_mp := str(engine.player_playmats.get(my_seat_init, engine.player_playmats.get(1, "")))
	var mp_mat_btn := Button.new(); mp_mat_btn.text = ""; mp_mat_btn.icon = _make_mp_mat_thumb.call(cur_mat_mp)
	mp_mat_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER; mp_mat_btn.expand_icon = true
	mp_mat_btn.custom_minimum_size = Vector2(130 if is_compact else 182, 84 if is_compact else 116)
	mp_mat_btn.add_theme_stylebox_override("normal", art_frame_style); mp_mat_btn.add_theme_stylebox_override("hover", art_frame_hover); mp_mat_btn.add_theme_stylebox_override("focus", art_frame_hover)
	mat_vbox.add_child(mp_mat_btn)
	var mat_c_row := HBoxContainer.new(); mat_c_row.alignment = BoxContainer.ALIGNMENT_CENTER; mat_c_row.add_theme_constant_override("separation", 4); mat_vbox.add_child(mat_c_row)
	var mat_prev := Button.new(); mat_prev.text = "◀"; mat_prev.custom_minimum_size = Vector2(34, 34); _style_mp_btn.call(mat_prev, mp_gold_col, mp_bronze_col, 13)
	var mat_pick := Button.new(); mat_pick.text = "Playmat"; mat_pick.custom_minimum_size = Vector2(74, 34); _style_mp_btn.call(mat_pick, mp_gold_col, mp_bronze_col, 14)
	var mat_next := Button.new(); mat_next.text = "▶"; mat_next.custom_minimum_size = Vector2(34, 34); _style_mp_btn.call(mat_next, mp_gold_col, mp_bronze_col, 13)
	mat_c_row.add_child(mat_prev); mat_c_row.add_child(mat_pick); mat_c_row.add_child(mat_next)
	var mp_b_mats: Array = engine.get_builtin_cosmetics_list("playmat") if engine.has_method("get_builtin_cosmetics_list") else []
	var mat_paths: Array[String] = [""]; var mat_names: Array[String] = ["Default"]
	for mi in mp_b_mats: mat_paths.append(str(mi["path"])); mat_names.append(str(mi["name"]))
	var mat_idx := [maxi(0, mat_paths.find(cur_mat_mp))]
	var mat_lbl := Label.new(); mat_lbl.text = mat_names[mat_idx[0]] if cur_mat_mp.is_empty() or mat_paths.find(cur_mat_mp) >= 0 else cur_mat_mp.get_file()
	mat_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; mat_lbl.add_theme_font_size_override("font_size", 11); mat_lbl.add_theme_color_override("font_color", Color(0.75, 0.80, 0.90, 0.85)); mat_vbox.add_child(mat_lbl)
	mat_prev.pressed.connect(func():
		mat_idx[0] = (mat_idx[0] - 1 + mat_paths.size()) % mat_paths.size()
		var p_path := mat_paths[mat_idx[0]]; var my_s: int = nm.get_local_seat_id() if nm else 1
		engine.set_player_playmat(my_s, p_path); mp_mat_btn.icon = _make_mp_mat_thumb.call(p_path); mat_lbl.text = mat_names[mat_idx[0]]; _auto_sync_mp.call()
	)
	mat_next.pressed.connect(func():
		mat_idx[0] = (mat_idx[0] + 1) % mat_paths.size()
		var p_path := mat_paths[mat_idx[0]]; var my_s: int = nm.get_local_seat_id() if nm else 1
		engine.set_player_playmat(my_s, p_path); mp_mat_btn.icon = _make_mp_mat_thumb.call(p_path); mat_lbl.text = mat_names[mat_idx[0]]; _auto_sync_mp.call()
	)
	var _pick_mp_mat := func():
		if OS.get_name() == "Android": OS.request_permissions()
		var fd := FileDialog.new(); fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE; fd.access = FileDialog.ACCESS_FILESYSTEM; fd.use_native_dialog = true
		fd.title = "Select Your Custom Playmat"; fd.add_filter("*.png, *.jpg, *.jpeg, *.webp", "Image Files"); hud.lobby_canvas.add_child(fd)
		fd.file_selected.connect(func(path: String):
			var my_s: int = nm.get_local_seat_id() if nm else 1
			engine.set_player_playmat(my_s, path); mp_mat_btn.icon = _make_mp_mat_thumb.call(path); mat_lbl.text = path.get_file(); _auto_sync_mp.call(); fd.queue_free()
		)
		fd.canceled.connect(func(): fd.queue_free()); fd.popup_centered(Vector2i(700, 500))
	var _open_mp_mat_gallery := func():
		var my_s: int = nm.get_local_seat_id() if nm else 1
		var c_p := str(engine.player_playmats.get(my_s, engine.player_playmats.get(1, "")))
		if engine.has_method("open_cosmetic_gallery_modal"):
			engine.open_cosmetic_gallery_modal(hud.lobby_canvas, "playmat", c_p, func(sel_path: String, sel_name: String):
				engine.set_player_playmat(my_s, sel_path); mp_mat_btn.icon = _make_mp_mat_thumb.call(sel_path); mat_lbl.text = sel_name; mat_idx[0] = maxi(0, mat_paths.find(sel_path)); _auto_sync_mp.call()
			, _pick_mp_mat)
		else:
			_pick_mp_mat.call()
	mp_mat_btn.pressed.connect(_open_mp_mat_gallery); mat_pick.pressed.connect(_open_mp_mat_gallery)

	# Seats Section with hairline dividers & 2x2 Seat Grid
	var seats_hdr_row := HBoxContainer.new(); seats_hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER; seats_hdr_row.add_theme_constant_override("separation", 12); mp_right_vbox.add_child(seats_hdr_row)
	var sl_l := ColorRect.new(); sl_l.color = Color(0.95, 0.86, 0.56, 0.35); sl_l.custom_minimum_size = Vector2(72, 1); sl_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sl_t := Label.new(); sl_t.text = "SEATS"; sl_t.add_theme_font_size_override("font_size", 14); sl_t.add_theme_color_override("font_color", Color(0.96, 0.96, 0.98, 0.94))
	var sl_r := ColorRect.new(); sl_r.color = Color(0.95, 0.86, 0.56, 0.35); sl_r.custom_minimum_size = Vector2(72, 1); sl_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seats_hdr_row.add_child(sl_l); seats_hdr_row.add_child(sl_t); seats_hdr_row.add_child(sl_r)

	var seats_grid := GridContainer.new()
	seats_grid.columns = 2
	seats_grid.add_theme_constant_override("h_separation", 14)
	seats_grid.add_theme_constant_override("v_separation", 8)
	mp_right_vbox.add_child(seats_grid)

	var seat_cards := {}
	for s in [1, 2, 3, 4]:
		var sp := PanelContainer.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.add_theme_stylebox_override("panel", mp_glass_style)
		var sl := Label.new()
		sl.add_theme_font_size_override("font_size", 12)
		sl.clip_text = true
		sp.add_child(sl)
		seats_grid.add_child(sp)
		seat_cards[s] = sl

	var refresh_seats := func():
		if not nm: return
		for s in [1, 2, 3, 4]:
			if not is_instance_valid(seat_cards.get(s)): continue
			var sl: Label = seat_cards[s]
			if nm.seat_to_peer.has(s):
				var d_ready: String = str(nm.seat_decks[s].get("deckName", "Ready")) if nm.seat_decks.has(s) else "Selecting..."
				sl.text = "P%d %s · %s" % [s, str(nm.seat_names.get(s, "Human")), d_ready]
				sl.add_theme_color_override("font_color", Color(0.62, 0.94, 0.68, 1.0) if nm.seat_decks.has(s) else mp_gold_col)
			else:
				sl.text = "P%d AI Bot · Random Deck" % s
				sl.add_theme_color_override("font_color", Color(0.68, 0.74, 0.85, 0.78))
	refresh_seats.call()

	# Bottom Footer: Disconnect | START MATCH
	var foot_center := CenterContainer.new()
	outer_vbox.add_child(foot_center)

	var foot_row := HBoxContainer.new()
	foot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	foot_row.add_theme_constant_override("separation", 32)
	foot_center.add_child(foot_row)

	var disc_btn := Button.new()
	disc_btn.text = "Disconnect"
	disc_btn.custom_minimum_size = Vector2(140, 46)
	_style_mp_btn.call(disc_btn, mp_del_col, mp_gold_col, 18)
	disc_btn.disabled = not (nm and nm.is_network_active())
	disc_btn.pressed.connect(func():
		if nm: nm.disconnect_game()
	)
	foot_row.add_child(disc_btn)

	var start_mp_btn := Button.new()
	start_mp_btn.text = "START MATCH"
	start_mp_btn.custom_minimum_size = Vector2(220, 48)
	_style_mp_btn.call(start_mp_btn, mp_green_col, mp_gold_col, 24 if is_compact else 30)
	start_mp_btn.disabled = not (nm and nm.is_hosting and nm.is_network_active())
	start_mp_btn.pressed.connect(func():
		if not nm or not nm.is_hosting or not nm.is_network_active(): return
		var final_decks: Dictionary = nm.seat_decks.duplicate(true)
		var dk_keys := cached_decks.keys()
		for s in [1, 2, 3, 4]:
			if not final_decks.has(s) and not dk_keys.is_empty():
				var pick_k = dk_keys[(s - 1) % dk_keys.size()]
				final_decks[s] = cached_decks[pick_k]
		var my_s: int = nm.get_local_seat_id()
		nm.submit_local_cosmetics(str(engine.player_sleeves.get(my_s, "")), str(engine.player_playmats.get(my_s, "")))
		nm.host_start_network_match(1, final_decks)
	)
	foot_row.add_child(start_mp_btn)

	if nm:
		var status_cb := func(txt: String, is_ok: bool):
			if is_instance_valid(status_lbl): status_lbl.text = txt
			if is_instance_valid(disc_btn): disc_btn.disabled = not nm.is_network_active()
			if is_instance_valid(start_mp_btn): start_mp_btn.disabled = not (nm.is_hosting and nm.is_network_active())
			if is_ok: _auto_sync_mp.call()
		var lobby_cb := func():
			refresh_seats.call()
			if is_instance_valid(disc_btn): disc_btn.disabled = not nm.is_network_active()
			if is_instance_valid(start_mp_btn): start_mp_btn.disabled = not (nm.is_hosting and nm.is_network_active())
		nm.lobby_updated.connect(lobby_cb)
		nm.connection_status_changed.connect(status_cb)
		hud.lobby_canvas.tree_exited.connect(func():
			if is_instance_valid(nm):
				if nm.lobby_updated.is_connected(lobby_cb): nm.lobby_updated.disconnect(lobby_cb)
				if nm.connection_status_changed.is_connected(status_cb): nm.connection_status_changed.disconnect(status_cb)
		)

	_update_mp_cmd_preview.call()
	hud.apply_custom_font(hud.lobby_canvas)
	root_margin.modulate.a = 0.0
	root_margin.scale = Vector2(0.84, 0.84)
	root_margin.call_deferred("set_pivot_offset", vp_sz * 0.5)
	var mp_in_tw := hud.lobby_canvas.create_tween().set_parallel(true)
	mp_in_tw.tween_property(bg, "modulate:a", 1.0, 0.46).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	mp_in_tw.tween_property(mp_fog, "modulate:a", 1.0, 0.52).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	mp_in_tw.tween_property(root_margin, "scale", Vector2.ONE, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	mp_in_tw.tween_property(root_margin, "modulate:a", 1.0, 0.54).set_delay(0.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


