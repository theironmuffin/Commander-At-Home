class_name HUDManager
extends Node

class ScrollableSelectButton extends Button:
	signal item_selected(index: int)
	var _hud: HUDManager = null
	var _picker_title: String = "SELECT OPTION"
	var _items: Array[Dictionary] = []
	var selected: int = -1
	var show_arrow: bool = true

	func _init(hud_mgr: HUDManager = null, title_str: String = "SELECT OPTION") -> void:
		_hud = hud_mgr
		_picker_title = title_str
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		clip_text = true
		text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		focus_mode = Control.FOCUS_ALL
		pressed.connect(_on_pressed)

	func clear() -> void:
		_items.clear()
		selected = -1
		text = ""

	func add_item(label_str: String, _id: int = -1) -> void:
		_items.append({"text": label_str, "metadata": null})
		if selected == -1:
			select(0)

	func set_item_metadata(idx: int, meta: Variant) -> void:
		if idx >= 0 and idx < _items.size():
			_items[idx]["metadata"] = meta

	func get_item_count() -> int:
		return _items.size()

	func get_item_text(idx: int) -> String:
		if idx >= 0 and idx < _items.size():
			return str(_items[idx].get("text", ""))
		return ""

	func get_item_metadata(idx: int) -> Variant:
		if idx >= 0 and idx < _items.size():
			return _items[idx].get("metadata", null)
		return null

	func select(idx: int) -> void:
		if _items.is_empty():
			selected = -1
			text = ""
			return
		selected = clampi(idx, 0, _items.size() - 1)
		text = str(_items[selected].get("text", "")) + ("  ▾" if show_arrow else "")

	func _on_pressed() -> void:
		if _hud == null or _items.is_empty(): return
		_hud.open_scrollable_picker(_picker_title, _items, selected, func(chosen_idx: int):
			select(chosen_idx)
			item_selected.emit(chosen_idx)
			if is_instance_valid(self):
				call_deferred("grab_focus")
		, self)

var _turn_banner_canvas: CanvasLayer = null
var _settings_closing: bool = false
var mp_lobby := HUDMultiplayerLobby.new()
var zone_menus := HUDZoneAndAbilityMenus.new()
var match_dialogs := HUDMatchDialogs.new()

func _get_eb() -> Node:
	return engine.get_node_or_null("/root/EventBus") if (engine and engine.is_inside_tree()) else null


var engine: Node = null

var life_labels: Dictionary = {}
var life_name_labels: Dictionary = {}
var cmd_dmg_labels: Dictionary = {}
var match_log_canvas: CanvasLayer = null
var settings_canvas: CanvasLayer = null
var lobby_canvas: CanvasLayer = null
var touch_bar_canvas: CanvasLayer = null
var game_setup_complete: bool = false
var touch_atk_btn: Button = null
var touch_controls_enabled: bool = false
var tracker_canvas: CanvasLayer = null
var life_hud_canvas: CanvasLayer = null

var mana_ui_label: RichTextLabel = null
var mana_badges_hbox: HBoxContainer = null
var yield_turn_btn: Button = null
var mp_priority_label: Label = null
var inspected_stack_item: Variant = null
var stack_inspector_canvas: CanvasLayer = null
var mana_canvas: CanvasLayer = null
var mana_panel_container: PanelContainer = null

var phase_ui_label: Label = null
var priority_ui_label: Label = null
var phase_step_buttons: Dictionary = {}
var primary_action_btn: Button = null

var card_preview_canvas: CanvasLayer = null
var card_preview_texture_rect: TextureRect = null
var card_preview_footer_label: Label = null

var loading_canvas: CanvasLayer = null
var loading_progress_bar: ProgressBar = null
var loading_status_label: Label = null

var search_canvas: CanvasLayer = null
var discard_remaining: int = 0
var _preview_card_id: int = 0
var _preview_flip_tween: Tween = null
var _preview_flip_face_idx: int = 0
var _preview_flip_rot_deg: float = 0.0
var token_canvas: CanvasLayer = null
var controller_help_canvas: CanvasLayer = null
var mulligan_canvas: CanvasLayer = null
var mulligan_status_label: Label = null
var mulligan_keep_btn: Button = null
var mulligan_redraw_btn: Button = null
var targeting_hud_canvas: CanvasLayer = null

var stack_panel_container: PanelContainer = null
var stack_list_vbox: VBoxContainer = null
var stack_header_label: Label = null
var stack_collapse_btn: Button = null
var stack_panel_collapsed: bool = false
static var _bezier_ui_tex: ImageTexture = null

static func _get_bezier_ui_texture() -> ImageTexture:
	if _bezier_ui_tex != null:
		return _bezier_ui_tex
	var w := 128
	var h := 32
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var v := float(y) / float(h - 1)
		var vt := clampf(v / 0.04, 0.0, 1.0)
		var vb := clampf((1.0 - v) / 0.04, 0.0, 1.0)
		var v_f := (vt * vt * (3.0 - 2.0 * vt)) * (vb * vb * (3.0 - 2.0 * vb))
		for x in range(w):
			var u := float(x) / float(w - 1)
			var d_raw := absf(u - 0.5) * 2.0
			var d := clampf((d_raw - 0.72) / 0.28, 0.0, 1.0)
			var bez := 1.0 - (d * d * (3.0 - 2.0 * d))
			var a := bez * v_f * 0.82
			img.set_pixel(x, y, Color(0.04, 0.07, 0.14, a))
	_bezier_ui_tex = ImageTexture.create_from_image(img)
	return _bezier_ui_tex

static func _make_bezier_stylebox(pad_l: int = 16, pad_r: int = 16, pad_t: int = 8, pad_b: int = 8, mod_col: Color = Color.WHITE) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = _get_bezier_ui_texture()
	sb.modulate_color = mod_col
	sb.content_margin_left = pad_l
	sb.content_margin_right = pad_r
	sb.content_margin_top = pad_t
	sb.content_margin_bottom = pad_b
	return sb

var targeting_attachment: Node3D = null
var active_target_callback: Callable = Callable()
var active_target_requirement: String = ""
var active_target_source: Node3D = null

static func apply_rounded_card_shader(rect: TextureRect, corner_radius: float = 0.036) -> void:
	if rect == null: return
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float corner_radius = 0.036;
void fragment() {
	vec2 card_size = vec2(0.635, 0.889);
	vec2 p = (UV - 0.5) * card_size;
	vec2 half_size = card_size * 0.5 - vec2(corner_radius);
	vec2 d = abs(p) - half_size;
	float dist = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - corner_radius;
	float alpha_mask = 1.0 - smoothstep(-0.0025, 0.0025, dist);
	vec4 tex_col = texture(TEXTURE, UV);
	COLOR = vec4(tex_col.rgb, tex_col.a * alpha_mask);
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("corner_radius", corner_radius)
	rect.material = mat

static func _stop_rect_flipper(rect: TextureRect) -> void:
	if rect == null or not is_instance_valid(rect): return
	if rect.has_meta("_flip_tween"):
		var old_tw: Variant = rect.get_meta("_flip_tween")
		if old_tw is Tween and (old_tw as Tween).is_valid():
			(old_tw as Tween).kill()
		rect.remove_meta("_flip_tween")
	rect.scale = Vector2.ONE
	rect.rotation = 0.0
	var parent_ctrl := rect.get_parent() as Control
	if parent_ctrl and is_instance_valid(parent_ctrl) and parent_ctrl.has_meta("_flip_base_y"):
		parent_ctrl.position.y = float(parent_ctrl.get_meta("_flip_base_y"))

static func _run_rect_flip_cycle(rect: TextureRect, entries: Array, start_idx: int, start_rot: float, req_counter: Array, my_req_id: int) -> void:
	if not is_instance_valid(rect) or my_req_id != int(req_counter[0]): return
	if entries.is_empty(): return
	var is_kamigawa_flip: bool = (entries.size() == 1 and bool(entries[0].get("is_flip", false)))
	if entries.size() < 2 and not is_kamigawa_flip: return
	var bounce_node: Control = rect.get_parent() as Control
	if bounce_node and not bounce_node.has_meta("_flip_base_y"):
		bounce_node.set_meta("_flip_base_y", bounce_node.position.y)
	var base_y: float = float(bounce_node.get_meta("_flip_base_y")) if bounce_node else 0.0
	var idx: int = start_idx
	var rot_state: float = start_rot
	while is_instance_valid(rect) and my_req_id == int(req_counter[0]) and rect.is_inside_tree():
		var wait_tw := rect.create_tween()
		rect.set_meta("_flip_tween", wait_tw)
		wait_tw.tween_interval(3.0)
		await wait_tw.finished
		if not is_instance_valid(rect) or my_req_id != int(req_counter[0]) or not rect.is_inside_tree(): return
		var sz: Vector2 = rect.size
		if sz.x < 10.0 or sz.y < 10.0: sz = rect.custom_minimum_size
		rect.pivot_offset = sz * 0.5
		if is_kamigawa_flip:
			var target_rot: float = PI if absf(rot_state) < 0.1 else 0.0
			var rot_tw := rect.create_tween().set_parallel(true)
			rect.set_meta("_flip_tween", rot_tw)
			rot_tw.tween_property(rect, "rotation", target_rot, 0.44).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			if bounce_node and is_instance_valid(bounce_node):
				rot_tw.tween_property(bounce_node, "position:y", base_y - 10.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				rot_tw.tween_property(bounce_node, "position:y", base_y, 0.22).set_delay(0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			await rot_tw.finished
			rot_state = target_rot
		else:
			var next_idx: int = (idx + 1) % entries.size()
			var tw1 := rect.create_tween().set_parallel(true)
			rect.set_meta("_flip_tween", tw1)
			tw1.tween_property(rect, "scale:x", 0.02, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			tw1.tween_property(rect, "scale:y", 1.05, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			if bounce_node and is_instance_valid(bounce_node):
				tw1.tween_property(bounce_node, "position:y", base_y - 14.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			await tw1.finished
			if not is_instance_valid(rect) or my_req_id != int(req_counter[0]) or not rect.is_inside_tree(): return
			var nxt_tex: Variant = entries[next_idx].get("tex", null)
			if nxt_tex is Texture2D and nxt_tex != null:
				rect.texture = nxt_tex
			idx = next_idx
			var tw2 := rect.create_tween().set_parallel(true)
			rect.set_meta("_flip_tween", tw2)
			tw2.tween_property(rect, "scale:x", 1.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw2.tween_property(rect, "scale:y", 1.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			if bounce_node and is_instance_valid(bounce_node):
				tw2.tween_property(bounce_node, "position:y", base_y, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			await tw2.finished

static func load_commander_preview_flipper(host_node: Node, rect: TextureRect, deck_entry: Dictionary, req_counter: Array) -> void:
	if rect == null or not is_instance_valid(rect) or host_node == null: return
	_stop_rect_flipper(rect)
	req_counter[0] = int(req_counter[0]) + 1
	var my_req_id: int = int(req_counter[0])
	var cmd_names: Array[String] = []
	var raw_cmd_str: String = str(deck_entry.get("commander", "")).strip_edges()
	if not raw_cmd_str.is_empty():
		for part in raw_cmd_str.split("|"):
			var p := part.strip_edges()
			if not p.is_empty() and not (p in cmd_names):
				cmd_names.append(p)
	elif deck_entry.get("commanders") is Array:
		for c_item in (deck_entry["commanders"] as Array):
			var p := str(c_item).strip_edges()
			if not p.is_empty() and not (p in cmd_names):
				cmd_names.append(p)
	var comp_name: String = str(deck_entry.get("companion", "")).strip_edges()
	if not comp_name.is_empty() and not (comp_name in cmd_names):
		cmd_names.append(comp_name)
	if cmd_names.is_empty():
		rect.texture = Card3D.get_default_card_back_texture()
		return
	var per_name_faces: Array = []
	per_name_faces.resize(cmd_names.size())
	var remaining := [cmd_names.size()]
	var _on_all_names_fetched := func():
		if my_req_id != int(req_counter[0]) or not is_instance_valid(rect): return
		var entries: Array = []
		for slot in per_name_faces:
			if slot is Array:
				for e in slot: entries.append(e)
		if entries.is_empty(): return
		for ei in range(entries.size()):
			var entry: Dictionary = entries[ei]
			var u: String = str(entry.get("url", ""))
			if u.is_empty(): continue
			var c_tex: Texture2D = CardManager.get_cached_image_texture(u)
			if c_tex != null:
				entry["tex"] = c_tex
				if ei == 0: rect.texture = c_tex
			else:
				var ei_cap: int = ei
				CardManager.fetch_texture_deduped(u, func(tex: Texture2D):
					if my_req_id != int(req_counter[0]) or not is_instance_valid(rect) or tex == null: return
					entry["tex"] = tex
					if ei_cap == 0: rect.texture = tex
				)
		_run_rect_flip_cycle(rect, entries, 0, 0.0, req_counter, my_req_id)

	for idx in range(cmd_names.size()):
		var cname: String = cmd_names[idx]
		var idx_cap: int = idx
		var http_c := HTTPRequest.new()
		host_node.add_child(http_c)
		http_c.request_completed.connect(func(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
			http_c.queue_free()
			var slot_entries: Array = []
			if code == 200:
				var j := JSON.new()
				if j.parse(body.get_string_from_utf8()) == OK and j.get_data() is Dictionary:
					var cd: Dictionary = j.get_data()
					var layout: String = str(cd.get("layout", ""))
					if cd.has("card_faces") and cd["card_faces"] is Array and (cd["card_faces"] as Array).size() >= 2 and layout != "flip":
						var f0: Dictionary = cd["card_faces"][0]
						var f1: Dictionary = cd["card_faces"][1]
						var u0: String = str(f0.get("image_uris", {}).get("normal", f0.get("image_uris", {}).get("large", "")))
						var u1: String = str(f1.get("image_uris", {}).get("normal", f1.get("image_uris", {}).get("large", "")))
						if not u0.is_empty(): slot_entries.append({"url": u0, "tex": null, "is_flip": false})
						if not u1.is_empty() and u1 != u0: slot_entries.append({"url": u1, "tex": null, "is_flip": false})
					if slot_entries.is_empty():
						var img_u := ""
						if cd.has("image_uris") and cd["image_uris"] is Dictionary:
							img_u = str(cd["image_uris"].get("normal", cd["image_uris"].get("large", "")))
						elif cd.has("card_faces") and cd["card_faces"] is Array and not (cd["card_faces"] as Array).is_empty():
							img_u = str(cd["card_faces"][0].get("image_uris", {}).get("normal", ""))
						if not img_u.is_empty():
							slot_entries.append({"url": img_u, "tex": null, "is_flip": (layout == "flip")})
			per_name_faces[idx_cap] = slot_entries
			remaining[0] -= 1
			if remaining[0] <= 0:
				_on_all_names_fetched.call()
		)
		http_c.request("https://api.scryfall.com/cards/named?exact=" + cname.uri_encode(), ["User-Agent: MTGBrawlSim/1.0", "Accept: */*"])

var _stack_row_slots: Dictionary = {}
var _stack_hide_seq: int = 0

static var _global_tooltip_theme: Theme = null

static func apply_global_tooltip_theme(engine_node: Node) -> void:
	if engine_node == null or not engine_node.is_inside_tree(): return
	var root_win := engine_node.get_tree().root
	if root_win == null: return
	var th: Theme = root_win.theme if root_win.theme != null else (_global_tooltip_theme if _global_tooltip_theme != null else Theme.new())
	_global_tooltip_theme = th
	var tp := StyleBoxFlat.new()
	tp.bg_color = Color(0.055, 0.072, 0.115, 0.97)
	tp.border_color = Color(0.86, 0.70, 0.34, 0.92)
	tp.set_border_width_all(2)
	tp.set_corner_radius_all(8)
	tp.content_margin_left = 12
	tp.content_margin_right = 12
	tp.content_margin_top = 8
	tp.content_margin_bottom = 8
	tp.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	tp.shadow_size = 8
	tp.shadow_offset = Vector2(0, 3)
	th.set_stylebox("panel", "TooltipPanel", tp)
	th.set_color("font_color", "TooltipLabel", Color(0.96, 0.93, 0.84, 1.0))
	th.set_color("font_shadow_color", "TooltipLabel", Color(0.0, 0.0, 0.0, 0.85))
	th.set_constant("shadow_offset_x", "TooltipLabel", 0)
	th.set_constant("shadow_offset_y", "TooltipLabel", 1)
	th.set_font_size("font_size", "TooltipLabel", 13)
	var ui_f: Font = engine_node.get_active_ui_font() if engine_node.has_method("get_active_ui_font") else null
	if ui_f != null:
		th.set_font("font", "TooltipLabel", ui_f)
	root_win.theme = th

func setup(main_engine: Node) -> void:
	engine = main_engine
	mp_lobby.setup(self)
	zone_menus.setup(self)
	match_dialogs.setup(self)
	apply_global_tooltip_theme(engine)
	touch_controls_enabled = DisplayServer.is_touchscreen_available() or (OS.get_name() in ["Android", "iOS"])
	setup_mana_ui()
	setup_stack_ui()
	setup_card_preview_ui()
	setup_life_hud()

	if _get_eb(): _get_eb().phase_changed.connect(func(_p): update_phase_ui())
	if _get_eb(): _get_eb().turn_changed.connect(func(pid, t):
		update_phase_ui()
		show_turn_banner(pid, t)
	)
	if _get_eb(): _get_eb().priority_changed.connect(func(_pid, _c): update_phase_ui())
	if _get_eb(): _get_eb().stack_changed.connect(func(_s):
		update_phase_ui()
		update_stack_ui()
	)
	if _get_eb(): _get_eb().mana_pool_changed.connect(func(_pool): update_mana_ui())
	if _get_eb(): _get_eb().life_total_changed.connect(_on_life_total_changed)
	if _get_eb(): _get_eb().damage_dealt.connect(func(_s, _t, _a): refresh_commander_damage_labels())

var _touch_drag_scroll_script: GDScript = null

func enable_touch_drag_scroll(scroll: ScrollContainer) -> void:
	if scroll == null or not is_instance_valid(scroll) or scroll.has_meta("touch_drag_enabled"):
		return
	scroll.set_meta("touch_drag_enabled", true)
	if _touch_drag_scroll_script == null:
		_touch_drag_scroll_script = GDScript.new()
		_touch_drag_scroll_script.source_code = """extends Node
var scroll: ScrollContainer
var dragging: bool = false
var was_swiping: bool = false
var drag_dist: float = 0.0
var start_pos: Vector2 = Vector2.ZERO
var start_scroll_v: int = 0
var vel_y: float = 0.0

var _blocked_until_msec: int = 0
var _buttons_blocked: bool = false

func _set_child_buttons_filter(root_n: Node, flt: Control.MouseFilter) -> void:
	for ch in root_n.get_children():
		if ch is BaseButton:
			(ch as Control).mouse_filter = flt
		_set_child_buttons_filter(ch, flt)

func _input(event: InputEvent) -> void:
	if scroll == null or not is_instance_valid(scroll) or not scroll.is_visible_in_tree():
		return
	var is_press_ev: bool = (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch)
	if is_press_ev:
		var pressed: bool = bool(event.pressed)
		var ev_pos: Vector2 = event.position
		if pressed:
			var top_picker := get_tree().root.find_child("ScrollablePickerUI", true, false)
			if top_picker != null and is_instance_valid(top_picker) and not top_picker.is_ancestor_of(scroll):
				return
			var vsb := scroll.get_v_scroll_bar()
			if vsb != null and is_instance_valid(vsb) and vsb.visible and vsb.get_global_rect().has_point(ev_pos):
				return
			var hsb := scroll.get_h_scroll_bar()
			if hsb != null and is_instance_valid(hsb) and hsb.visible and hsb.get_global_rect().has_point(ev_pos):
				return
			if scroll.get_global_rect().has_point(ev_pos):
				dragging = true
				was_swiping = false
				drag_dist = 0.0
				vel_y = 0.0
				start_pos = ev_pos
				start_scroll_v = scroll.scroll_vertical
		elif dragging or Time.get_ticks_msec() < _blocked_until_msec:
			dragging = false
			if was_swiping or Time.get_ticks_msec() < _blocked_until_msec:
				was_swiping = false
				_blocked_until_msec = Time.get_ticks_msec() + 140
				get_viewport().set_input_as_handled()
		return
	if dragging and (event is InputEventScreenDrag or (event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0)):
		var dy: float = event.position.y - start_pos.y
		drag_dist = maxf(drag_dist, absf(dy))
		if drag_dist > 8.0:
			if not _buttons_blocked:
				_buttons_blocked = true
				_set_child_buttons_filter(scroll, Control.MOUSE_FILTER_IGNORE)
			was_swiping = true
			_blocked_until_msec = Time.get_ticks_msec() + 160
			scroll.scroll_vertical = maxi(0, int(roundf(float(start_scroll_v) - dy)))
			vel_y = -event.relative.y / maxf(get_process_delta_time(), 0.008)
			get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if _buttons_blocked and not dragging and Time.get_ticks_msec() >= _blocked_until_msec:
		_buttons_blocked = false
		if scroll != null and is_instance_valid(scroll):
			_set_child_buttons_filter(scroll, Control.MOUSE_FILTER_PASS)
	if not dragging and absf(vel_y) > 8.0 and scroll != null and is_instance_valid(scroll) and scroll.is_visible_in_tree():
		scroll.scroll_vertical = maxi(0, scroll.scroll_vertical + int(roundf(vel_y * delta)))
		vel_y *= exp(-7.5 * delta)
"""
		_touch_drag_scroll_script.reload()
	var h := Node.new()
	h.name = "TouchDragScrollHelper"
	h.set_script(_touch_drag_scroll_script)
	h.set("scroll", scroll)
	scroll.add_child(h)

const _AAA_SKIP_CANVASES := ["DeckSelectorUI", "MultiplayerLobbyUI", "SettingsMenuUI", "LoadingScreenUI", "ControllerCursorUI"]
const _AAA_HUD_CANVASES := ["HUDLayer", "LifeHUD", "ManaHUD", "StackHUD", "PhaseHUD", "CardPreviewUI", "StationPreviewUI"]

func _apply_aaa_popup_theme(node: Node, is_popup_root: bool) -> void:
	var aaa_gold := Color(0.98, 0.89, 0.56, 1.0)
	var aaa_light_gold := Color(0.96, 0.88, 0.62, 1.0)
	var aaa_bronze := Color(0.84, 0.38, 0.12, 1.0)
	var aaa_sage := Color(0.58, 0.88, 0.64, 1.0)
	var aaa_coral := Color(0.92, 0.42, 0.34, 1.0)

	if node is ColorRect and not is_popup_root:
		var cr := node as ColorRect
		if cr.color.a >= 0.40 and cr.color.r < 0.18 and cr.color.b < 0.22 and cr.anchor_right >= 0.99 and cr.anchor_bottom >= 0.99:
			cr.color = Color(0.04, 0.07, 0.14, 0.88)
			cr.mouse_filter = Control.MOUSE_FILTER_STOP

	if node is PanelContainer:
		var pc := node as PanelContainer
		pc.add_theme_stylebox_override("panel", _make_bezier_stylebox(40, 40, 16, 16))

	if node is LineEdit or node is TextEdit:
		node.add_theme_stylebox_override("normal", _make_bezier_stylebox(22, 22, 6, 6))
		node.add_theme_stylebox_override("focus", _make_bezier_stylebox(22, 22, 6, 6, Color(1.30, 1.35, 1.50, 1.0)))
		node.add_theme_color_override("font_color", aaa_light_gold)

	if node is Label:
		var lbl := node as Label
		var cur_fc := lbl.get_theme_color("font_color")
		if cur_fc.r > 0.85 and cur_fc.g > 0.70 and cur_fc.b < 0.55:
			lbl.add_theme_color_override("font_color", aaa_gold)
		lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
		lbl.add_theme_constant_override("shadow_offset_x", 0)
		lbl.add_theme_constant_override("shadow_offset_y", 2)
		lbl.add_theme_constant_override("shadow_outline_size", 2)

	if node is Button and not (node is OptionButton) and not (node is CheckBox):
		var btn := node as Button
		# Keep card-art thumbnail buttons intact (when icon != null and text is empty or icon_alignment centered)
		if btn.icon == null or not btn.text.is_empty():
			var txt_l := btn.text.to_lower()
			var norm_c := aaa_light_gold
			if "keep" in txt_l or "confirm" in txt_l or "done" in txt_l or "save" in txt_l or "start" in txt_l or "accept" in txt_l:
				norm_c = aaa_sage
			elif "cancel" in txt_l or "decline" in txt_l or "close" in txt_l or "delete" in txt_l or "quit" in txt_l or "forfeit" in txt_l:
				norm_c = aaa_coral
			btn.flat = false
			btn.add_theme_color_override("font_color", norm_c)
			btn.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.82, 1.0))
			btn.add_theme_color_override("font_focus_color", Color(1.0, 0.96, 0.82, 1.0))
			btn.add_theme_color_override("font_pressed_color", aaa_bronze)
			btn.add_theme_color_override("font_disabled_color", Color(0.50, 0.50, 0.54, 0.42))
			btn.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.52))
			btn.add_theme_constant_override("shadow_offset_x", 0)
			btn.add_theme_constant_override("shadow_offset_y", 2)
			btn.add_theme_constant_override("shadow_outline_size", 2)
			btn.add_theme_stylebox_override("normal", _make_bezier_stylebox(22, 22, 6, 6, Color.WHITE))
			btn.add_theme_stylebox_override("hover", _make_bezier_stylebox(22, 22, 6, 6, Color(1.35, 1.40, 1.55, 1.0)))
			btn.add_theme_stylebox_override("pressed", _make_bezier_stylebox(22, 22, 6, 6, Color(0.82, 0.86, 0.95, 1.0)))
			btn.add_theme_stylebox_override("disabled", _make_bezier_stylebox(22, 22, 6, 6, Color(0.75, 0.75, 0.80, 0.55)))
			btn.add_theme_stylebox_override("focus", _make_bezier_stylebox(22, 22, 6, 6, Color(1.35, 1.25, 1.05, 1.0)))
			if not btn.has_meta("_aaa_hover_wired"):
				btn.set_meta("_aaa_hover_wired", true)
				btn.mouse_entered.connect(func():
					if is_instance_valid(btn) and not btn.disabled and btn.focus_mode != Control.FOCUS_NONE:
						btn.grab_focus()
				)

	for ch in node.get_children():
		_apply_aaa_popup_theme(ch, false)

func apply_custom_font(node: Node) -> void:
	_apply_custom_font_inner(node)
	if node is CanvasLayer and not (node.name in _AAA_SKIP_CANVASES) and not (node.name in _AAA_HUD_CANVASES):
		if not node.has_meta("_aaa_themed"):
			node.set_meta("_aaa_themed", true)
			_apply_aaa_popup_theme(node, true)
			var vp_sz := engine.get_viewport().get_visible_rect().size if engine else Vector2(1280, 720)
			for ch in node.get_children():
				if ch is CenterContainer or ch is PanelContainer:
					var ctrl := ch as Control
					ctrl.modulate.a = 0.0
					ctrl.scale = Vector2(0.92, 0.92)
					ctrl.call_deferred("set_pivot_offset", vp_sz * 0.5)
					var tw := node.create_tween().set_parallel(true)
					tw.tween_property(ctrl, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
					tw.tween_property(ctrl, "modulate:a", 1.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
					break

func _apply_custom_font_inner(node: Node) -> void:
	if node is ScrollContainer:
		enable_touch_drag_scroll(node as ScrollContainer)
	var ui_font: Font = engine.get_active_ui_font() if engine and engine.has_method("get_active_ui_font") else (engine.BELEREN_FONT if engine else null)
	if node is Label or node is Button or node is OptionButton or node is LineEdit or node is CheckBox:
		if ui_font: node.add_theme_font_override("font", ui_font)
	elif node is RichTextLabel:
		if ui_font:
			node.add_theme_font_override("normal_font", ui_font)
			node.add_theme_font_override("bold_font", ui_font)
	elif node is Label3D:
		if engine and engine.BELEREN_FONT: node.font = engine.BELEREN_FONT

	if node is Button or node is OptionButton:
		if not node.has_theme_stylebox_override("focus"):
			node.add_theme_stylebox_override("focus", _make_bezier_stylebox(22, 22, 6, 6, Color(1.35, 1.25, 1.05, 1.0)))

	if node is PanelContainer and not node.has_theme_stylebox_override("panel"):
		node.add_theme_stylebox_override("panel", _make_bezier_stylebox(32, 32, 12, 12))
	elif node is Button and not node.has_theme_stylebox_override("normal"):
		var bn := _make_bezier_stylebox(22, 22, 6, 6, Color.WHITE)
		var bh := _make_bezier_stylebox(22, 22, 6, 6, Color(1.35, 1.40, 1.55, 1.0))
		var bp := _make_bezier_stylebox(22, 22, 6, 6, Color(0.82, 0.86, 0.95, 1.0))
		var bd := _make_bezier_stylebox(22, 22, 6, 6, Color(0.75, 0.75, 0.80, 0.55))
		node.add_theme_stylebox_override("normal", bn)
		node.add_theme_stylebox_override("hover", bh)
		node.add_theme_stylebox_override("pressed", bp)
		node.add_theme_stylebox_override("disabled", bd)
		node.add_theme_color_override("font_color", Color(0.96, 0.88, 0.62, 1.0))
		node.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.82, 1.0))

	for child in node.get_children():
		_apply_custom_font_inner(child)

func refresh_player_names() -> void:
	for pid in life_name_labels.keys():
		var lbl: Label = life_name_labels[pid]
		if is_instance_valid(lbl):
			lbl.text = engine.get_player_display_name(pid)
	if engine.has_method("refresh_command_info_stations"):
		engine.refresh_command_info_stations()
	update_phase_ui()

func set_game_setup_complete(is_ready: bool) -> void:
	game_setup_complete = is_ready
	if not is_ready:
		hide_card_preview()
		hide_player_station_preview()
	if is_ready:
		setup_phase_hud()
	setup_touch_action_bar()

func setup_touch_action_bar() -> void:
	if touch_bar_canvas and is_instance_valid(touch_bar_canvas):
		touch_bar_canvas.queue_free()
		touch_bar_canvas = null

func setup_life_hud() -> void:
	life_hud_canvas = CanvasLayer.new()
	life_hud_canvas.name = "LifeTrackerHUD"
	engine.add_child(life_hud_canvas)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.anchor_left = 1.0; margin.anchor_right = 1.0; margin.anchor_top = 0.0; margin.anchor_bottom = 0.0
	margin.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	life_hud_canvas.add_child(margin)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(34, 34, 12, 12))
	margin.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	# Life totals & Commander damage are displayed on the 3D Command Info Stations around the central stack.

	var settings_btn := Button.new()
	settings_btn.text = "⚙ Settings"
	settings_btn.custom_minimum_size = Vector2(120, 32)
	settings_btn.add_theme_font_size_override("font_size", 13)
	settings_btn.pressed.connect(func(): toggle_settings_menu())
	vbox.add_child(settings_btn)

	var emote_btn := Button.new()
	emote_btn.text = "💬 Ping"
	emote_btn.custom_minimum_size = Vector2(120, 28)
	emote_btn.add_theme_font_size_override("font_size", 12)
	emote_btn.pressed.connect(func():
		var pings := ["In Response!", "Thinking...", "Pass Priority", "Nice Play!"]
		open_choice_popup("QUICK TABLE PING", pings, func(p_idx: int):
			if p_idx >= 0 and p_idx < pings.size():
				var msg: String = pings[p_idx]
				show_toast("%s: %s" % [engine.get_player_display_name(engine.local_player_id), msg], Color(0.55, 0.88, 1.0, 1.0))
				if engine.is_network_multiplayer() and engine.network_manager:
					engine.network_manager.dispatch_game_action("QUICK_EMOTE", {"msg": msg})
		)
	)
	vbox.add_child(emote_btn)

	apply_custom_font(life_hud_canvas)
	setup_touch_action_bar()

func _on_life_total_changed(player_id: int, new_total: int, _amount: int) -> void:
	if life_labels.has(player_id):
		life_labels[player_id].text = "DEAD" if new_total <= 0 else str(new_total)

func setup_mana_ui() -> void:
	mana_canvas = CanvasLayer.new()
	mana_canvas.name = "GameHUD"
	engine.add_child(mana_canvas)

	var mana_margin := MarginContainer.new()
	mana_margin.name = "ManaMargin"
	mana_margin.add_theme_constant_override("margin_top", 20)
	mana_margin.add_theme_constant_override("margin_left", 20)
	mana_margin.set_anchors_preset(Control.PRESET_TOP_LEFT)
	mana_canvas.add_child(mana_margin)

	mana_panel_container = PanelContainer.new()
	mana_panel_container.add_theme_stylebox_override("panel", _make_bezier_stylebox(34, 34, 10, 10))
	mana_margin.add_child(mana_panel_container)

	mana_badges_hbox = HBoxContainer.new()
	mana_badges_hbox.add_theme_constant_override("separation", 6)
	mana_panel_container.add_child(mana_badges_hbox)

	apply_custom_font(mana_canvas)
	mana_panel_container.visible = false

func update_mana_ui() -> void:
	var total_mana := 0
	for color in engine.mana_pool.keys():
		total_mana += int(engine.mana_pool[color])
	var rest_count: int = engine.restricted_mana.size() if "restricted_mana" in engine else 0

	if mana_panel_container and mana_badges_hbox:
		for ch in mana_badges_hbox.get_children():
			ch.queue_free()
		if total_mana > 0 or rest_count > 0:
			mana_panel_container.visible = true
			var color_tints := {
				"W": Color(0.95, 0.90, 0.72), "U": Color(0.32, 0.68, 0.98),
				"B": Color(0.65, 0.48, 0.85), "R": Color(0.95, 0.38, 0.30),
				"G": Color(0.34, 0.82, 0.48), "C": Color(0.75, 0.78, 0.84)
			}
			for color in ["W", "U", "B", "R", "G", "C"]:
				var count: int = int(engine.mana_pool.get(color, 0))
				if count <= 0: continue
				var badge_btn := Button.new()
				badge_btn.custom_minimum_size = Vector2(54, 30)
				badge_btn.text = " %d" % count
				badge_btn.tooltip_text = "Click to drain 1 {%s} mana" % color
				var icon_path: String = engine.MANA_ICONS.get(color, "")
				if not icon_path.is_empty():
					var tex := load(icon_path) as Texture2D
					if tex:
						badge_btn.icon = tex
						badge_btn.expand_icon = true
				else:
					badge_btn.text = "{%s} %d" % [color, count]
				var bs := StyleBoxFlat.new()
				var tc: Color = color_tints.get(color, Color(0.8, 0.8, 0.8))
				bs.bg_color = Color(tc.r * 0.22, tc.g * 0.22, tc.b * 0.22, 0.95)
				bs.border_color = tc; bs.set_border_width_all(1)
				bs.corner_radius_top_left = 12; bs.corner_radius_top_right = 12; bs.corner_radius_bottom_left = 12; bs.corner_radius_bottom_right = 12
				bs.content_margin_left = 8; bs.content_margin_right = 8; bs.content_margin_top = 3; bs.content_margin_bottom = 3
				badge_btn.add_theme_stylebox_override("normal", bs)
				badge_btn.add_theme_stylebox_override("hover", bs)
				badge_btn.add_theme_font_size_override("font_size", 14)
				var c_cap: String = color
				badge_btn.pressed.connect(func():
					if int(engine.mana_pool.get(c_cap, 0)) > 0:
						engine.mana_pool[c_cap] = int(engine.mana_pool[c_cap]) - 1
						if _get_eb(): _get_eb().notify_mana(engine.mana_pool)
				)
				mana_badges_hbox.add_child(badge_btn)
			if rest_count > 0:
				var rest_lbl := Button.new()
				rest_lbl.custom_minimum_size = Vector2(54, 30)
				rest_lbl.text = "🔒 %d" % rest_count
				var r_tips: Array[String] = []
				for rm in engine.restricted_mana:
					r_tips.append("{%s} (%s)" % [str(rm.get("color", "C")), str(rm.get("restriction", "Restricted"))])
				rest_lbl.tooltip_text = "Restricted Mana (Click to clear oldest): " + ", ".join(r_tips)
				var rs := StyleBoxFlat.new()
				rs.bg_color = Color(0.24, 0.18, 0.10, 0.95); rs.border_color = Color(0.95, 0.72, 0.25, 0.9); rs.set_border_width_all(1)
				rs.corner_radius_top_left = 12; rs.corner_radius_top_right = 12; rs.corner_radius_bottom_left = 12; rs.corner_radius_bottom_right = 12
				rs.content_margin_left = 8; rs.content_margin_right = 8
				rest_lbl.add_theme_stylebox_override("normal", rs)
				rest_lbl.add_theme_font_size_override("font_size", 12)
				rest_lbl.pressed.connect(func():
					if not engine.restricted_mana.is_empty():
						engine.restricted_mana.pop_back()
						if _get_eb(): _get_eb().notify_mana(engine.mana_pool)
				)
				mana_badges_hbox.add_child(rest_lbl)
			apply_custom_font(mana_badges_hbox)
		else:
			mana_panel_container.visible = false


func setup_stack_ui() -> void:
	if not mana_canvas: return

	var stack_margin := MarginContainer.new()
	stack_margin.name = "StackPanelMargin"
	stack_margin.add_theme_constant_override("margin_top", 145)
	stack_margin.add_theme_constant_override("margin_left", 20)
	stack_margin.set_anchors_preset(Control.PRESET_TOP_LEFT)
	mana_canvas.add_child(stack_margin)

	stack_panel_container = PanelContainer.new()
	stack_panel_container.custom_minimum_size = Vector2(320, 0)
	stack_panel_container.add_theme_stylebox_override("panel", _make_bezier_stylebox(34, 34, 12, 12))
	stack_margin.add_child(stack_panel_container)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 6)
	stack_panel_container.add_child(outer_vbox)

	var header_hbox := HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 6)
	outer_vbox.add_child(header_hbox)

	stack_header_label = Label.new()
	stack_header_label.text = "THE STACK (0)"
	stack_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack_header_label.add_theme_font_size_override("font_size", 13)
	stack_header_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	header_hbox.add_child(stack_header_label)

	stack_collapse_btn = Button.new()
	stack_collapse_btn.text = "▾"
	stack_collapse_btn.custom_minimum_size = Vector2(26, 24)
	stack_collapse_btn.pressed.connect(func():
		stack_panel_collapsed = not stack_panel_collapsed
		stack_collapse_btn.text = "▸" if stack_panel_collapsed else "▾"
		stack_list_vbox.visible = not stack_panel_collapsed
	)
	header_hbox.add_child(stack_collapse_btn)

	stack_list_vbox = VBoxContainer.new()
	stack_list_vbox.add_theme_constant_override("separation", 5)
	outer_vbox.add_child(stack_list_vbox)

	apply_custom_font(stack_margin)
	stack_panel_container.visible = false

func _resolve_stack_preview_card(item: Variant) -> Node3D:
	if item is Node3D and is_instance_valid(item):
		return item
	if item != null and "source_card" in item and is_instance_valid(item.source_card):
		return item.source_card
	var raw_name: String = str(item.name) if (item != null and "name" in item) else ""
	var clean_name: String = raw_name.split(" [")[0].replace("Emblem — ", "").strip_edges().to_lower()
	if clean_name.is_empty(): return null
	var pools: Array = []
	if "player_emblems" in engine and engine.player_emblems is Dictionary:
		for pid in engine.player_emblems.keys():
			var arr = engine.player_emblems[pid]
			if arr is Array: pools.append_array(arr)
	pools.append_array(engine.battlefield_non_lands)
	pools.append_array(engine.battlefield_lands)
	pools.append_array(engine.command_zone_cards)
	for c in pools:
		if is_instance_valid(c) and str(c.card_data.get("name", "")).to_lower() == clean_name:
			return c
	return null

func update_stack_ui() -> void:
	if not stack_panel_container or not stack_list_vbox: return

	var count: int = engine.active_stack.size()
	var active_set := {}
	for item in engine.active_stack:
		active_set[item] = true

	# Slide out and remove items no longer on the stack
	var to_remove: Array = []
	for k in _stack_row_slots.keys():
		if not active_set.has(k):
			to_remove.append(k)
	for k in to_remove:
		var slot_ctrl: Control = _stack_row_slots[k]
		_stack_row_slots.erase(k)
		if inspected_stack_item == k:
			inspected_stack_item = null
			hide_card_preview()
		if is_instance_valid(slot_ctrl):
			var old_gpos: Vector2 = slot_ctrl.global_position
			var old_sz: Vector2 = slot_ctrl.size
			if slot_ctrl.get_parent() != null:
				slot_ctrl.get_parent().remove_child(slot_ctrl)
			self.add_child(slot_ctrl)
			slot_ctrl.position = old_gpos
			slot_ctrl.size = old_sz
			var out_tw := slot_ctrl.create_tween().set_parallel(true)
			out_tw.tween_property(slot_ctrl, "position:x", old_gpos.x - 420.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			out_tw.tween_property(slot_ctrl, "modulate:a", 0.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			out_tw.chain().tween_callback(func():
				if is_instance_valid(slot_ctrl): slot_ctrl.queue_free()
			)

	if count == 0:
		_stack_hide_seq += 1
		var seq_cap: int = _stack_hide_seq
		stack_header_label.text = "THE STACK (0)"
		if not to_remove.is_empty():
			stack_panel_container.create_tween().tween_interval(0.36).finished.connect(func():
				if seq_cap == _stack_hide_seq and engine.active_stack.is_empty() and is_instance_valid(stack_panel_container):
					stack_panel_container.visible = false
			)
		else:
			stack_panel_container.visible = false
		return

	_stack_hide_seq += 1
	stack_panel_container.visible = true
	stack_header_label.text = "THE STACK (%d)" % count
	stack_list_vbox.visible = not stack_panel_collapsed

	var new_stagger_idx: int = 0
	var order_idx: int = 0
	for i in range(count - 1, -1, -1):
		var item = engine.active_stack[i]
		var r_mod := Color(1.30, 1.40, 1.65, 1.0) if i == count - 1 else Color.WHITE

		var item_name: String = ""
		var ctrl_id: int = 1
		var target_val: Variant = null
		if item is Node3D:
			item_name = str(item.card_data.get("name", "Spell"))
			ctrl_id = engine.get_card_owner_id(item)
			if item.has_meta("chosen_target"): target_val = item.get_meta("chosen_target")
		else:
			item_name = str(item.name)
			ctrl_id = int(item.controller_id)
			target_val = item.target_ref

		var tag_txt := "[SPELL]"
		var tag_col := Color(0.55, 0.85, 1.0, 1.0)
		if not (item is Node3D):
			if "[Saga" in item_name:
				tag_txt = "[SAGA]"
				tag_col = Color(0.98, 0.80, 0.35, 1.0)
			elif "[Triggered" in item_name:
				tag_txt = "[TRIGGER]"
				tag_col = Color(0.95, 0.65, 0.35, 1.0)
			else:
				tag_txt = "[ABILITY]"
				tag_col = Color(0.62, 0.92, 0.65, 1.0)

		if _stack_row_slots.has(item) and is_instance_valid(_stack_row_slots[item]):
			var existing_slot: Control = _stack_row_slots[item]
			var existing_rp: PanelContainer = existing_slot.get_node_or_null("RowPanel") as PanelContainer
			if existing_rp:
				existing_rp.add_theme_stylebox_override("panel", _make_bezier_stylebox(10, 10, 6, 6, r_mod))
				var nl: Label = existing_rp.find_child("NameLabel", true, false) as Label
				if nl:
					nl.text = "%d. %s %s" % [i + 1, tag_txt, item_name]
					nl.add_theme_color_override("font_color", tag_col if i != count - 1 else Color(1.0, 0.96, 0.80, 1.0))
			stack_list_vbox.move_child(existing_slot, order_idx)
			order_idx += 1
			continue

		var slot_ctrl := Control.new()
		slot_ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_ctrl.custom_minimum_size = Vector2(280, 0)
		slot_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var row_panel := PanelContainer.new()
		row_panel.name = "RowPanel"
		row_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
		row_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		row_panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(10, 10, 6, 6, r_mod))
		slot_ctrl.add_child(row_panel)

		var info_vbox := VBoxContainer.new()
		info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_panel.add_child(info_vbox)

		var name_lbl := Label.new()
		name_lbl.name = "NameLabel"
		name_lbl.text = "%d. %s %s" % [i + 1, tag_txt, item_name]
		name_lbl.add_theme_font_size_override("font_size", 12)
		name_lbl.add_theme_color_override("font_color", tag_col if i != count - 1 else Color(1.0, 0.96, 0.80, 1.0))
		info_vbox.add_child(name_lbl)

		var target_str := ""
		if target_val is Node3D and is_instance_valid(target_val):
			target_str = " → %s" % str(target_val.card_data.get("name", "Target"))
		elif target_val is int and int(target_val) > 0:
			target_str = " → %s" % engine.get_player_display_name(int(target_val))

		var sub_lbl := Label.new()
		sub_lbl.text = "%s%s" % [engine.get_player_display_name(ctrl_id), target_str]
		sub_lbl.add_theme_font_size_override("font_size", 10)
		sub_lbl.add_theme_color_override("font_color", Color(0.6, 0.8, 0.95, 1.0))
		info_vbox.add_child(sub_lbl)

		var eff_preview := str(MagicRules.get_card_attribute(item.card_data, "oracle_text", "")) if item is Node3D else str(item.effect_text)
		eff_preview = eff_preview.replace("\n", " ").strip_edges()
		if eff_preview.length() > 54: eff_preview = eff_preview.substr(0, 51) + "..."
		if not eff_preview.is_empty():
			var eff_lbl := Label.new()
			eff_lbl.text = eff_preview
			eff_lbl.add_theme_font_size_override("font_size", 9)
			eff_lbl.add_theme_color_override("font_color", Color(0.76, 0.78, 0.84, 0.90))
			eff_lbl.clip_text = true
			info_vbox.add_child(eff_lbl)

		var item_cap = item
		row_panel.mouse_entered.connect(func():
			inspected_stack_item = item_cap
			if engine.has_method("update_targeting_arcs"): engine.update_targeting_arcs()
			var p_card: Node3D = _resolve_stack_preview_card(item_cap)
			if p_card != null:
				show_card_preview(p_card)
		)
		row_panel.mouse_exited.connect(func():
			if inspected_stack_item == item_cap:
				inspected_stack_item = null
				if engine.has_method("update_targeting_arcs"): engine.update_targeting_arcs()
				hide_card_preview()
		)

		stack_list_vbox.add_child(slot_ctrl)
		stack_list_vbox.move_child(slot_ctrl, order_idx)
		order_idx += 1
		_stack_row_slots[item] = slot_ctrl
		apply_custom_font(slot_ctrl)

		var target_h: float = maxf(52.0, row_panel.get_combined_minimum_size().y)
		row_panel.position.x = -420.0
		row_panel.modulate.a = 0.0
		var stagger_delay: float = float(new_stagger_idx) * 0.11
		new_stagger_idx += 1
		var in_tw := slot_ctrl.create_tween().set_parallel(true)
		in_tw.tween_property(slot_ctrl, "custom_minimum_size:y", target_h, 0.36).set_delay(stagger_delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		in_tw.tween_property(row_panel, "position:x", 0.0, 0.42).set_delay(stagger_delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		in_tw.tween_property(row_panel, "modulate:a", 1.0, 0.28).set_delay(stagger_delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func open_stack_inspector_popup(item: Variant) -> void:
	if item == null or not is_instance_valid(item): return
	close_stack_inspector_popup()
	inspected_stack_item = item
	if engine.has_method("update_targeting_arcs"):
		engine.update_targeting_arcs()

	var title_txt := ""
	var ctrl_id := 1
	var eff_txt := ""
	var tgt_val: Variant = null
	var cost_txt := ""
	if item is Node3D:
		title_txt = str(item.card_data.get("name", "Spell"))
		ctrl_id = engine.get_card_owner_id(item)
		eff_txt = item.get_active_oracle_text() if item.has_method("get_active_oracle_text") else str(item.card_data.get("oracle_text", ""))
		cost_txt = str(item.card_data.get("mana_cost", ""))
		if item.has_meta("chosen_target"): tgt_val = item.get_meta("chosen_target")
	else:
		title_txt = str(item.get("name"))
		ctrl_id = int(item.get("controller_id"))
		eff_txt = str(item.get("effect_text"))
		tgt_val = item.get("target_ref")

	var tgt_str := "None"
	if tgt_val is Node3D and is_instance_valid(tgt_val):
		tgt_str = str(tgt_val.card_data.get("name", "Permanent"))
	elif tgt_val is int and int(tgt_val) > 0:
		tgt_str = engine.get_player_display_name(int(tgt_val))

	stack_inspector_canvas = CanvasLayer.new()
	stack_inspector_canvas.name = "StackInspectorUI"
	stack_inspector_canvas.layer = 18
	engine.add_child(stack_inspector_canvas)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack_inspector_canvas.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360, 0)
	panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(40, 40, 16, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)
	var t_lbl := Label.new()
	t_lbl.text = "%s %s" % [title_txt, cost_txt]
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.add_theme_font_size_override("font_size", 16)
	t_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
	hdr.add_child(t_lbl)

	var close_b := Button.new()
	close_b.text = "✕"
	close_b.custom_minimum_size = Vector2(30, 30)
	close_b.pressed.connect(func(): close_stack_inspector_popup())
	hdr.add_child(close_b)

	var meta_lbl := Label.new()
	meta_lbl.text = "Controller: %s  •  Target: %s" % [engine.get_player_display_name(ctrl_id), tgt_str]
	meta_lbl.add_theme_font_size_override("font_size", 12)
	meta_lbl.add_theme_color_override("font_color", Color(0.62, 0.85, 1.0))
	vbox.add_child(meta_lbl)

	vbox.add_child(HSeparator.new())

	var body_lbl := Label.new()
	body_lbl.text = eff_txt if not eff_txt.is_empty() else "(No rules text)"
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.custom_minimum_size = Vector2(320, 0)
	body_lbl.add_theme_font_size_override("font_size", 13)
	vbox.add_child(body_lbl)

	apply_custom_font(stack_inspector_canvas)

func close_stack_inspector_popup() -> void:
	inspected_stack_item = null
	if stack_inspector_canvas and is_instance_valid(stack_inspector_canvas):
		stack_inspector_canvas.queue_free()
		stack_inspector_canvas = null
	if engine and engine.has_method("update_targeting_arcs"):
		engine.update_targeting_arcs()

func setup_phase_hud() -> void:
	if phase_ui_label and phase_ui_label.is_inside_tree(): return
	var hud_parent: Node = mana_canvas if mana_canvas else engine

	var phase_margin := MarginContainer.new()
	phase_margin.name = "PhaseHUDContainer"
	phase_margin.add_theme_constant_override("margin_top", 16)
	phase_margin.anchor_left = 0.5; phase_margin.anchor_right = 0.5; phase_margin.anchor_top = 0.0; phase_margin.anchor_bottom = 0.0
	phase_margin.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hud_parent.add_child(phase_margin)

	var phase_panel := PanelContainer.new()
	phase_panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(48, 48, 10, 10))
	phase_margin.add_child(phase_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	phase_panel.add_child(vbox)

	phase_ui_label = Label.new()
	phase_ui_label.name = "PhaseLabel"
	phase_ui_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase_ui_label.add_theme_font_size_override("font_size", 14)
	phase_ui_label.add_theme_color_override("font_color", Color(1, 0.85, 0.4, 1))
	vbox.add_child(phase_ui_label)

	var stepper_hbox := HBoxContainer.new()
	stepper_hbox.name = "PhaseStepperBar"
	stepper_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	stepper_hbox.add_theme_constant_override("separation", 4)
	vbox.add_child(stepper_hbox)

	phase_step_buttons.clear()
	var phase_order: Array[TurnManager.TurnPhase] = [
		TurnManager.TurnPhase.UNTAP, TurnManager.TurnPhase.UPKEEP, TurnManager.TurnPhase.DRAW_STEP, TurnManager.TurnPhase.PRECOMBAT_MAIN,
		TurnManager.TurnPhase.COMBAT_BEGIN, TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS, TurnManager.TurnPhase.COMBAT_DECLARE_BLOCKERS, TurnManager.TurnPhase.COMBAT_DAMAGE, TurnManager.TurnPhase.COMBAT_END,
		TurnManager.TurnPhase.POSTCOMBAT_MAIN, TurnManager.TurnPhase.END, TurnManager.TurnPhase.CLEANUP
	]
	for p in phase_order:
		if p == TurnManager.TurnPhase.COMBAT_BEGIN or p == TurnManager.TurnPhase.POSTCOMBAT_MAIN:
			var sep := VSeparator.new()
			sep.custom_minimum_size = Vector2(4, 24)
			stepper_hbox.add_child(sep)

		var step_btn := Button.new()
		step_btn.custom_minimum_size = Vector2(34, 28)
		step_btn.text = TurnManager.PHASE_ICONS.get(p, "?")
		step_btn.tooltip_text = "%s (Click to toggle Auto-Pass Stop)" % TurnManager.PHASE_NAMES.get(p, "")
		step_btn.pressed.connect(func(): engine.turn_manager.toggle_stop(p))
		stepper_hbox.add_child(step_btn)
		phase_step_buttons[p] = step_btn

	var yield_sep := VSeparator.new()
	yield_sep.custom_minimum_size = Vector2(4, 24)
	stepper_hbox.add_child(yield_sep)

	yield_turn_btn = Button.new()
	yield_turn_btn.text = "⏭ Yield"
	yield_turn_btn.custom_minimum_size = Vector2(74, 28)
	yield_turn_btn.tooltip_text = "Pass priority automatically until your next turn (stops on stack/combat/phase stops)"
	yield_turn_btn.add_theme_font_size_override("font_size", 11)
	yield_turn_btn.pressed.connect(func(): engine.turn_manager.toggle_yield_until_my_turn())
	stepper_hbox.add_child(yield_turn_btn)

	priority_ui_label = Label.new()
	priority_ui_label.name = "PriorityLabel"
	priority_ui_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	priority_ui_label.add_theme_font_size_override("font_size", 11)
	priority_ui_label.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0, 1))
	priority_ui_label.queue_free(); priority_ui_label = null

	var mp_row := HBoxContainer.new()
	mp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mp_row.add_theme_constant_override("separation", 8)
	vbox.add_child(mp_row)

	mp_priority_label = Label.new()
	mp_priority_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mp_priority_label.add_theme_font_size_override("font_size", 11)
	mp_priority_label.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0, 0.95))
	mp_row.add_child(mp_priority_label)

	if engine.is_network_multiplayer():
		var nudge_btn := Button.new()
		nudge_btn.text = "🔔"
		nudge_btn.tooltip_text = "Politely nudge the player holding priority"
		nudge_btn.custom_minimum_size = Vector2(28, 22)
		nudge_btn.add_theme_font_size_override("font_size", 11)
		nudge_btn.pressed.connect(func():
			if engine.turn_manager and engine.is_human_seat(engine.turn_manager.priority_player_id) and engine.turn_manager.priority_player_id != engine.local_player_id:
				engine.network_manager.dispatch_game_action("PING_SEAT", {"target_pid": engine.turn_manager.priority_player_id})
				show_toast("Nudged %s" % engine.get_player_display_name(engine.turn_manager.priority_player_id), Color(0.85, 0.85, 0.55, 1.0))
		)
		mp_row.add_child(nudge_btn)

		var emote_btn := MenuButton.new()
		emote_btn.text = "💬"
		emote_btn.tooltip_text = "Quick Table Emote"
		emote_btn.custom_minimum_size = Vector2(28, 22)
		emote_btn.add_theme_font_size_override("font_size", 11)
		var em_pop := emote_btn.get_popup()
		var emotes := ["Nice play!", "Thinking...", "Hold on, response!", "Pass", "Good game!"]
		for ei in range(emotes.size()):
			em_pop.add_item(emotes[ei], ei)
		em_pop.id_pressed.connect(func(eid: int):
			var msg: String = str(emotes[eid])
			engine.network_manager.dispatch_game_action("QUICK_EMOTE", {"pid": engine.local_player_id, "msg": msg})
			engine.spawn_floating_3d_text(engine.local_player_id, msg, Color(0.65, 0.90, 1.0, 1.0))
		)
		mp_row.add_child(emote_btn)

		var sync_btn := Button.new()
		sync_btn.text = "⟳"
		sync_btn.tooltip_text = "Request state resync from Host"
		sync_btn.custom_minimum_size = Vector2(28, 22)
		sync_btn.add_theme_font_size_override("font_size", 11)
		sync_btn.pressed.connect(func():
			if engine.network_manager.is_hosting:
				engine.sync_network_state()
			else:
				engine.network_manager.dispatch_game_action("REQUEST_RESYNC", {})
			show_toast("Syncing table state...", Color(0.55, 0.85, 1.0, 1.0))
		)
		mp_row.add_child(sync_btn)

	# Bottom-right Stacked Action Bar
	var action_margin := MarginContainer.new()
	action_margin.name = "TurnActionHUD"
	action_margin.add_theme_constant_override("margin_right", 24)
	action_margin.add_theme_constant_override("margin_bottom", 24)
	action_margin.anchor_left = 1.0; action_margin.anchor_right = 1.0; action_margin.anchor_top = 1.0; action_margin.anchor_bottom = 1.0
	action_margin.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	action_margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud_parent.add_child(action_margin)

	var action_vbox := VBoxContainer.new()
	action_vbox.add_theme_constant_override("separation", 8)
	action_margin.add_child(action_vbox)

	primary_action_btn = Button.new()
	primary_action_btn.text = "Next"
	primary_action_btn.custom_minimum_size = Vector2(210, 44)
	primary_action_btn.add_theme_font_size_override("font_size", 13)
	primary_action_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var prim_style := StyleBoxFlat.new()
	prim_style.bg_color = Color(0.18, 0.34, 0.24, 0.96); prim_style.border_color = engine.UI_BORDER; prim_style.set_border_width_all(2)
	prim_style.corner_radius_top_left = 8; prim_style.corner_radius_top_right = 8; prim_style.corner_radius_bottom_left = 8; prim_style.corner_radius_bottom_right = 8
	prim_style.content_margin_left = 14; prim_style.content_margin_right = 14; prim_style.content_margin_top = 8; prim_style.content_margin_bottom = 8
	primary_action_btn.add_theme_stylebox_override("normal", prim_style)
	primary_action_btn.add_theme_stylebox_override("hover", prim_style)
	primary_action_btn.pressed.connect(func(): engine.turn_manager.request_primary_action())
	action_vbox.add_child(primary_action_btn)

	update_phase_ui()
	apply_custom_font(phase_margin)
	apply_custom_font(action_margin)

func update_phase_ui() -> void:
	if not phase_ui_label: return
	var tm: TurnManager = engine.turn_manager
	var active_name: String = engine.get_player_display_name(tm.active_player_id)
	var prio_name: String = engine.get_player_display_name(tm.priority_player_id)
	var table_tags: Array[String] = []
	if not engine.battlefield_day_night.is_empty():
		table_tags.append("☀ Day" if engine.battlefield_day_night == "Day" else "🌙 Night")
	if engine.monarch_player_id > 0:
		table_tags.append("👑 Monarch: %s" % engine.get_player_display_name(engine.monarch_player_id))
	if engine.initiative_player_id > 0:
		table_tags.append("🗺 Initiative: %s" % engine.get_player_display_name(engine.initiative_player_id))
	var loc_d: Dictionary = engine.player_dungeons.get(engine.local_player_id, {}) if "player_dungeons" in engine else {}
	if not loc_d.is_empty():
		table_tags.append("🏰 %s: %s" % [str(loc_d.get("name", "Dungeon")), DungeonManager.get_room_display_name(loc_d)])
	var tag_suffix := ("  [" + " | ".join(table_tags) + "]") if not table_tags.is_empty() else ""
	var new_text := "%s | Turn %d — %s%s" % [active_name, tm.turn_number, TurnManager.PHASE_NAMES[tm.current_turn_phase], tag_suffix]
	if phase_ui_label.text != new_text:
		phase_ui_label.text = new_text

	if priority_ui_label:
		var stack_hint := " | Stack: %d [ENTER to Resolve]" % engine.active_stack.size() if not engine.active_stack.is_empty() else ""
		priority_ui_label.text = "Priority: %s (Passes: %d/4) [SPACE: Action, P: Debug Step]%s" % [prio_name, tm.priority_passes_count, stack_hint]

	if mp_priority_label:
		var is_mp: bool = engine.is_network_multiplayer()
		var p_status := ""
		if tm.priority_player_id == engine.local_player_id:
			p_status = "⚡ YOUR PRIORITY" + (" (Yielding)" if tm.pass_until_my_turn else "")
			mp_priority_label.add_theme_color_override("font_color", Color(0.55, 0.96, 0.65, 1.0))
		elif engine.is_human_seat(tm.priority_player_id):
			p_status = "⏳ Waiting for %s..." % prio_name
			mp_priority_label.add_theme_color_override("font_color", Color(0.62, 0.85, 1.0, 1.0))
		else:
			p_status = "🤖 %s thinking..." % prio_name
			mp_priority_label.add_theme_color_override("font_color", Color(0.95, 0.82, 0.48, 0.95))
		if is_mp and engine.network_manager:
			var seat_chips: Array[String] = []
			for s_id in [1, 2, 3, 4]:
				var tag := "P%d" % s_id
				if engine.is_player_eliminated(s_id):
					tag += "💀"
				elif not engine.is_human_seat(s_id):
					tag += "🤖"
				elif tm.priority_player_id == s_id:
					tag += "⚡"
				elif bool(engine.network_manager.seat_yielding.get(s_id, false)):
					tag += "⏭"
				else:
					tag += "✓"
				seat_chips.append(tag)
			p_status += "   |   " + "  ".join(seat_chips)
		mp_priority_label.text = p_status

	for p in phase_step_buttons.keys():
		var btn: Button = phase_step_buttons[p]
		var is_current: bool = (p == tm.current_turn_phase)
		var has_stop: bool = bool(tm.phase_stops.get(p, false))
		btn.text = TurnManager.PHASE_ICONS.get(p, "?") + ("●" if has_stop else "")

		btn.pivot_offset = btn.size * 0.5
		if is_current:
			btn.scale = Vector2(1.14, 1.14)
			btn.add_theme_color_override("font_color", Color(0.08, 0.06, 0.02, 1.0))
			var cur_sb := StyleBoxFlat.new()
			cur_sb.bg_color = Color(0.94, 0.75, 0.22, 0.98)
			cur_sb.border_color = Color(1.0, 0.96, 0.74, 1.0)
			cur_sb.set_border_width_all(2)
			cur_sb.set_corner_radius_all(6)
			cur_sb.content_margin_left = 6; cur_sb.content_margin_right = 6
			cur_sb.content_margin_top = 3; cur_sb.content_margin_bottom = 3
			cur_sb.shadow_color = Color(1.0, 0.84, 0.28, 0.65)
			cur_sb.shadow_size = 6
			btn.add_theme_stylebox_override("normal", cur_sb)
			btn.add_theme_stylebox_override("hover", cur_sb)
		else:
			btn.scale = Vector2.ONE
			var s_mod := Color.WHITE
			if has_stop:
				s_mod = Color(1.65, 1.25, 0.75, 1.0)
				btn.add_theme_color_override("font_color", Color(1.0, 0.72, 0.25, 1.0))
			else:
				btn.add_theme_color_override("font_color", Color(0.65, 0.70, 0.80, 0.85))
			var s_bez := _make_bezier_stylebox(6, 6, 3, 3, s_mod)
			btn.add_theme_stylebox_override("normal", s_bez)
			btn.add_theme_stylebox_override("hover", _make_bezier_stylebox(6, 6, 3, 3, s_mod * 1.2))

	if yield_turn_btn:
		var is_yielding: bool = bool(tm.pass_until_my_turn)
		yield_turn_btn.text = "⏭ Yielding" if is_yielding else "⏭ Yield"
		var y_mod := Color(0.95, 1.65, 1.15, 1.0) if is_yielding else Color.WHITE
		var ys := _make_bezier_stylebox(10, 10, 4, 4, y_mod)
		yield_turn_btn.add_theme_stylebox_override("normal", ys)
		yield_turn_btn.add_theme_stylebox_override("hover", _make_bezier_stylebox(10, 10, 4, 4, y_mod * 1.2))

	if primary_action_btn:
		var holds_local_prio: bool = (tm.priority_player_id == engine.local_player_id)
		primary_action_btn.disabled = not holds_local_prio
		if not holds_local_prio:
			primary_action_btn.text = "Waiting: %s" % prio_name.left(14)
		elif not engine.active_stack.is_empty():
			var top_item = engine.active_stack[-1]
			var top_name: String = str(top_item.name) if not (top_item is Node3D) else str(top_item.card_data.get("name", "Spell"))
			primary_action_btn.text = "Resolve: %s" % top_name.left(18)
		elif tm.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS:
			var atk_count := 0
			for c in engine.battlefield_non_lands:
				if is_instance_valid(c) and bool(c.get("is_attacking")): atk_count += 1
			primary_action_btn.text = "Confirm Attackers (%d)" % atk_count if atk_count > 0 else "Skip Combat"
		elif tm.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_BLOCKERS:
			var blk_count := 0
			for c in engine.battlefield_non_lands:
				if is_instance_valid(c) and bool(c.get("is_blocking")): blk_count += 1
			primary_action_btn.text = "Confirm Blockers (%d)" % blk_count if blk_count > 0 else "No Blocks"
		elif tm.current_turn_phase == TurnManager.TurnPhase.UNTAP:
			primary_action_btn.text = "To Upkeep"
		elif tm.current_turn_phase == TurnManager.TurnPhase.UPKEEP:
			primary_action_btn.text = "To Draw"
		elif tm.current_turn_phase == TurnManager.TurnPhase.DRAW_STEP:
			primary_action_btn.text = "To Main 1"
		elif tm.current_turn_phase == TurnManager.TurnPhase.PRECOMBAT_MAIN:
			primary_action_btn.text = "To Combat" if tm._has_eligible_attackers(tm.active_player_id) else "End Turn"
		elif tm.current_turn_phase == TurnManager.TurnPhase.COMBAT_BEGIN:
			primary_action_btn.text = "Declare Attackers"
		elif tm.current_turn_phase == TurnManager.TurnPhase.COMBAT_DAMAGE:
			primary_action_btn.text = "End Combat"
		elif tm.current_turn_phase == TurnManager.TurnPhase.COMBAT_END:
			primary_action_btn.text = "To Main 2"
		elif tm.current_turn_phase == TurnManager.TurnPhase.POSTCOMBAT_MAIN:
			primary_action_btn.text = "End Turn"
		elif tm.current_turn_phase == TurnManager.TurnPhase.END:
			primary_action_btn.text = "To Cleanup"
		else:
			primary_action_btn.text = "Next Turn"

var _preview_tween: Tween = null
var _preview_showing: bool = false

func setup_card_preview_ui() -> void:
	card_preview_canvas = CanvasLayer.new()
	card_preview_canvas.name = "CardPreviewUI"
	card_preview_canvas.layer = 105
	engine.add_child(card_preview_canvas)

	var panel := PanelContainer.new()
	panel.name = "PreviewPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.custom_minimum_size = Vector2(284, 0)
	panel.offset_left = -304; panel.offset_right = -20; panel.offset_top = -492; panel.offset_bottom = -86
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	card_preview_canvas.add_child(panel)

	var anim_wrap := Control.new()
	anim_wrap.name = "PreviewAnimWrap"
	anim_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anim_wrap.custom_minimum_size = Vector2(284, 410)
	panel.add_child(anim_wrap)

	var preview_vbox := VBoxContainer.new()
	preview_vbox.name = "PreviewVBox"
	preview_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_vbox.set_anchors_preset(Control.PRESET_TOP_WIDE)
	preview_vbox.add_theme_constant_override("separation", 6)
	anim_wrap.add_child(preview_vbox)

	var art_holder := Control.new()
	art_holder.name = "CardArtHolder"
	art_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_holder.custom_minimum_size = Vector2(284, 384)
	preview_vbox.add_child(art_holder)

	var shadow_rect := ColorRect.new()
	shadow_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shadow_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	var shadow_shader := Shader.new()
	shadow_shader.code = """shader_type canvas_item;
void fragment() {
	vec2 p = UV - vec2(0.515, 0.518);
	vec2 half_sz = vec2(0.415, 0.432);
	float r = 0.045;
	vec2 d = abs(p) - half_sz + vec2(r);
	float dist = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
	float soft = exp(-max(dist, 0.0) * 34.0) * (1.0 - smoothstep(0.05, 0.11, dist));
	COLOR = vec4(0.0, 0.0, 0.0, soft * 0.68);
}"""
	var shadow_mat := ShaderMaterial.new()
	shadow_mat.shader = shadow_shader
	shadow_rect.material = shadow_mat
	art_holder.add_child(shadow_rect)

	var art_center := CenterContainer.new()
	art_center.name = "PreviewArtCenter"
	art_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	art_holder.add_child(art_center)

	card_preview_texture_rect = TextureRect.new()
	card_preview_texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_preview_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	card_preview_texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card_preview_texture_rect.custom_minimum_size = Vector2(260, 364)
	card_preview_texture_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var preview_shader := Shader.new()
	preview_shader.code = """shader_type canvas_item;
void fragment() {
	vec2 card_size = vec2(0.635, 0.889);
	float corner_radius = 0.032;
	vec2 p = (UV - 0.5) * card_size;
	vec2 half_size = card_size * 0.5 - vec2(corner_radius);
	vec2 d = abs(p) - half_size;
	float dist = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - corner_radius;
	float alpha_mask = 1.0 - smoothstep(-0.002, 0.002, dist);
	vec4 tex_col = texture(TEXTURE, UV);
	COLOR = vec4(tex_col.rgb, tex_col.a * alpha_mask);
}"""
	var preview_mat := ShaderMaterial.new()
	preview_mat.shader = preview_shader
	card_preview_texture_rect.material = preview_mat
	art_center.add_child(card_preview_texture_rect)

	var footer_wrap := Control.new()
	footer_wrap.name = "PreviewFooterWrap"
	footer_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_wrap.visible = false
	preview_vbox.add_child(footer_wrap)

	var footer_bg := ColorRect.new()
	footer_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var footer_shader := Shader.new()
	footer_shader.code = """shader_type canvas_item;
void fragment() {
	float d = clamp(abs(UV.x - 0.5) * 2.0, 0.0, 1.0);
	float bez = 1.0 - (d * d * (3.0 - 2.0 * d));
	float v_feather = smoothstep(0.0, 0.18, UV.y) * smoothstep(1.0, 0.82, UV.y);
	COLOR = vec4(0.04, 0.07, 0.14, pow(bez, 1.25) * v_feather * 0.90);
}"""
	var footer_mat := ShaderMaterial.new()
	footer_mat.shader = footer_shader
	footer_bg.material = footer_mat
	footer_wrap.add_child(footer_bg)

	var footer_margin := MarginContainer.new()
	footer_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	footer_margin.add_theme_constant_override("margin_left", 16)
	footer_margin.add_theme_constant_override("margin_right", 16)
	footer_margin.add_theme_constant_override("margin_top", 5)
	footer_margin.add_theme_constant_override("margin_bottom", 5)
	footer_wrap.add_child(footer_margin)

	card_preview_footer_label = Label.new()
	card_preview_footer_label.name = "PreviewFooter"
	card_preview_footer_label.custom_minimum_size = Vector2(252, 0)
	card_preview_footer_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_preview_footer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_preview_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_preview_footer_label.add_theme_font_size_override("font_size", 12)
	card_preview_footer_label.add_theme_color_override("font_color", Color(0.96, 0.88, 0.62, 1.0))
	card_preview_footer_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.75))
	card_preview_footer_label.add_theme_constant_override("shadow_offset_y", 1)
	footer_margin.add_child(card_preview_footer_label)

	apply_custom_font(card_preview_canvas)
	panel.visible = false

func _reset_preview_flip_state() -> void:
	if _preview_flip_tween != null and _preview_flip_tween.is_valid():
		_preview_flip_tween.kill()
	_preview_flip_tween = null
	_preview_flip_rot_deg = 0.0
	if card_preview_texture_rect and is_instance_valid(card_preview_texture_rect):
		card_preview_texture_rect.scale = Vector2.ONE
		card_preview_texture_rect.rotation = 0.0
	if card_preview_canvas and is_instance_valid(card_preview_canvas):
		var ac: Control = card_preview_canvas.find_child("PreviewArtCenter", true, false) as Control
		if ac:
			ac.position.y = 0.0

func _is_preview_dfc_card(card: Node3D) -> bool:
	if card == null or not is_instance_valid(card): return false
	var layout: String = MagicRules.get_layout(card.card_data)
	if layout == "flip": return false
	if not MagicRules.has_multiple_faces(card.card_data): return false
	if layout in ["transform", "modal_dfc", "double_faced_token", "reversible_card", "meld"]:
		return true
	if card.has_method("_get_face_image_url"):
		var u0: String = str(card._get_face_image_url(0))
		var u1: String = str(card._get_face_image_url(1))
		return not u1.is_empty() and u1 != u0
	return false

func _get_preview_face_texture(card: Node3D, face_idx: int) -> Texture2D:
	if card == null or not is_instance_valid(card): return null
	if face_idx == 1:
		if "stored_back_texture" in card and card.stored_back_texture != null:
			return card.stored_back_texture
	else:
		if "stored_front_texture" in card and card.stored_front_texture != null:
			return card.stored_front_texture
	if card.has_method("_get_face_image_url"):
		var u: String = str(card._get_face_image_url(face_idx))
		if not u.is_empty():
			var cached_t: Texture2D = CardManager.get_cached_image_texture(u)
			if cached_t != null:
				return cached_t
			if card.has_method("_fetch_face_texture"):
				card._fetch_face_texture(face_idx)
	return null

func _schedule_preview_flip(card: Node3D, expected_cid: int) -> void:
	if _preview_card_id != expected_cid or not _preview_showing: return
	if card == null or not is_instance_valid(card): return
	if card_preview_canvas == null or card_preview_texture_rect == null: return
	var layout: String = MagicRules.get_layout(card.card_data)
	var is_kamigawa_flip: bool = (layout == "flip")
	var is_dfc: bool = _is_preview_dfc_card(card)
	if not is_kamigawa_flip and not is_dfc: return
	var ac: Control = card_preview_canvas.find_child("PreviewArtCenter", true, false) as Control
	while _preview_card_id == expected_cid and _preview_showing and is_instance_valid(card) and is_instance_valid(card_preview_texture_rect):
		if _preview_flip_tween != null and _preview_flip_tween.is_valid():
			_preview_flip_tween.kill()
		_preview_flip_tween = card_preview_canvas.create_tween()
		_preview_flip_tween.tween_interval(3.0)
		await _preview_flip_tween.finished
		if _preview_card_id != expected_cid or not _preview_showing or not is_instance_valid(card) or not is_instance_valid(card_preview_texture_rect): return
		var sz: Vector2 = card_preview_texture_rect.size
		if sz.x < 10.0 or sz.y < 10.0: sz = card_preview_texture_rect.custom_minimum_size
		card_preview_texture_rect.pivot_offset = sz * 0.5
		if is_kamigawa_flip:
			var target_rot: float = PI if absf(_preview_flip_rot_deg) < 0.1 else 0.0
			_preview_flip_tween = card_preview_canvas.create_tween().set_parallel(true)
			_preview_flip_tween.tween_property(card_preview_texture_rect, "rotation", target_rot, 0.44).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			if ac and is_instance_valid(ac):
				_preview_flip_tween.tween_property(ac, "position:y", -10.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				_preview_flip_tween.tween_property(ac, "position:y", 0.0, 0.22).set_delay(0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			await _preview_flip_tween.finished
			_preview_flip_rot_deg = target_rot
		else:
			var next_face: int = 1 - _preview_flip_face_idx
			_preview_flip_tween = card_preview_canvas.create_tween().set_parallel(true)
			_preview_flip_tween.tween_property(card_preview_texture_rect, "scale:x", 0.02, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			_preview_flip_tween.tween_property(card_preview_texture_rect, "scale:y", 1.05, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			if ac and is_instance_valid(ac):
				_preview_flip_tween.tween_property(ac, "position:y", -14.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			await _preview_flip_tween.finished
			if _preview_card_id != expected_cid or not _preview_showing or not is_instance_valid(card) or not is_instance_valid(card_preview_texture_rect): return
			var nxt_tex: Texture2D = _get_preview_face_texture(card, next_face)
			if nxt_tex != null:
				card_preview_texture_rect.texture = nxt_tex
				_preview_flip_face_idx = next_face
			_preview_flip_tween = card_preview_canvas.create_tween().set_parallel(true)
			_preview_flip_tween.tween_property(card_preview_texture_rect, "scale:x", 1.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_preview_flip_tween.tween_property(card_preview_texture_rect, "scale:y", 1.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			if ac and is_instance_valid(ac):
				_preview_flip_tween.tween_property(ac, "position:y", 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			await _preview_flip_tween.finished

func show_card_preview(card: Node3D) -> void:
	if engine and engine.has_method("is_table_interaction_blocked") and engine.is_table_interaction_blocked():
		hide_card_preview()
		return
	if card_preview_canvas == null: return
	var panel: Control = card_preview_canvas.get_node_or_null("PreviewPanel")
	if not panel: return
	var new_cid := card.get_instance_id()
	var same_card: bool = (_preview_card_id == new_cid and _preview_showing)
	_preview_card_id = new_cid
	if not same_card:
		_reset_preview_flip_state()
		_preview_flip_face_idx = int(card.get("active_face_index")) if card.get("active_face_index") != null else 0
		if _is_preview_dfc_card(card) and card.has_method("_fetch_face_texture"):
			card._fetch_face_texture(1 - _preview_flip_face_idx)
	var tex: Texture2D = engine._get_card_texture(card)
	if tex == null and card.has_method("_fetch_face_texture"):
		var cid := new_cid
		if card.has_signal("card_texture_ready") and not card.card_texture_ready.is_connected(_on_preview_card_texture_ready):
			card.card_texture_ready.connect(_on_preview_card_texture_ready.bind(cid), CONNECT_ONE_SHOT)
		card._fetch_face_texture(int(card.get("active_face_index")) if card.get("active_face_index") != null else 0)
	if tex:
		if not same_card:
			card_preview_texture_rect.texture = tex
		var status_parts: Array[String] = []
		if MagicRules.is_creature(card.card_data, 0, card) and card.is_on_battlefield:
			var dp: int = int(card.get("dynamic_power")) if card.get("dynamic_power") != null else 0
			var dt: int = int(card.get("dynamic_toughness")) if card.get("dynamic_toughness") != null else 0
			var bp: int = MagicRules.get_base_power(card.card_data)
			var bt: int = MagicRules.get_base_toughness(card.card_data)
			if dp != bp or dt != bt:
				status_parts.append("P/T: %d/%d" % [dp, dt])
			if bool(card.get("has_summoning_sickness")) and not (card.has_method("has_keyword") and bool(card.has_keyword("haste"))):
				status_parts.append("Summoning Sickness")
		for kw in ["flying", "first strike", "double strike", "deathtouch", "lifelink", "trample", "vigilance", "haste", "reach", "menace", "hexproof", "shroud", "indestructible", "ward", "defender", "flash", "skulk", "fear", "intimidate", "shadow", "horsemanship", "infect", "wither", "toxic", "prowess", "exalted"]:
			if card.has_method("has_keyword") and bool(card.has_keyword(kw)):
				if kw == "ward" and card.has_meta("granted_ward_cost"):
					status_parts.append("Ward %s" % str(card.get_meta("granted_ward_cost")))
				else:
					status_parts.append(kw.capitalize())
		if card.is_on_battlefield:
			if "abilities_removed" in card and bool(card.abilities_removed):
				status_parts.append("Loses All Abilities")
			var cant_a := CombatManager.is_creature_cant_attack(card)
			var cant_b := CombatManager.is_creature_cant_block(card)
			if cant_a and cant_b:
				status_parts.append("Can't Attack or Block")
			elif cant_a:
				status_parts.append("Can't Attack")
			elif cant_b:
				status_parts.append("Can't Block")
			if ZoneManager.is_untap_prevented(card, true) or (card.has_meta("skip_next_untap") and bool(card.get_meta("skip_next_untap"))):
				status_parts.append("Doesn't Untap")
		var plus_cnt: int = int(card.get("counter_amount")) if card.get("counter_amount") != null else 0
		if plus_cnt != 0:
			status_parts.append("%+d/%+d Counters" % [plus_cnt, plus_cnt])
		var custom_cnt: Variant = card.get("custom_counters")
		if custom_cnt is Dictionary:
			for k in custom_cnt.keys():
				var v: int = int(custom_cnt[k])
				if v > 0:
					status_parts.append("%s: %d" % [str(k).capitalize(), v])
		if bool(card.get("is_attacking")):
			var tgt_pid: int = int(card.get("attacking_target_player_id")) if card.get("attacking_target_player_id") != null else 0
			status_parts.append("Attacking %s" % engine.get_player_display_name(tgt_pid))
		elif bool(card.get("is_blocking")):
			status_parts.append("Blocking")
		if card.has_meta("unearthed") and bool(card.get_meta("unearthed")):
			status_parts.append("Unearthed")
		if card.get("goaded_by_player_id") != null and int(card.get("goaded_by_player_id")) > 0:
			status_parts.append("Goaded")
		var prot_l: Array = card.parsed_abilities.get("protection_from", [])
		if not prot_l.is_empty():
			status_parts.append("Protection from " + ", ".join(prot_l).capitalize())
		var c_stats: Variant = card.get("custom_statuses")
		if c_stats is Array:
			for cs in c_stats: status_parts.append(str(cs))

		var footer_lines: Array[String] = []
		if not status_parts.is_empty():
			footer_lines.append(" • ".join(status_parts))
		var granted_acts: Variant = card.get("layer_granted_activated_abilities")
		if granted_acts is Array:
			for ga in granted_acts:
				if ga is Dictionary:
					var ga_cost := str(ga.get("cost_raw", "")).strip_edges()
					var ga_eff := str(ga.get("effect_raw", "")).strip_edges()
					var ga_txt := ("%s: %s" % [ga_cost, ga_eff]) if not ga_cost.is_empty() else ga_eff
					if not ga_txt.is_empty():
						footer_lines.append("Granted: " + ga_txt)
		if card.has_meta("temp_granted_abilities"):
			var tga: Variant = card.get_meta("temp_granted_abilities")
			if tga is Dictionary:
				for t_act in tga.get("activated_abilities", []):
					if t_act is Dictionary:
						var tc := str(t_act.get("cost_raw", "")).strip_edges()
						var te := str(t_act.get("effect_raw", "")).strip_edges()
						footer_lines.append("Granted (EOT): " + (("%s: %s" % [tc, te]) if not tc.is_empty() else te))
				for t_trig in tga.get("triggered_abilities", []):
					if t_trig is Dictionary:
						var tre := str(t_trig.get("event_raw", "")).strip_edges()
						var trf := str(t_trig.get("effect_raw", "")).strip_edges()
						footer_lines.append("Granted (EOT): %s, %s" % [tre, trf])
		var atts_p: Variant = card.get("attachments")
		if atts_p is Array and not atts_p.is_empty():
			var att_names: Array[String] = []
			for att_n in atts_p:
				if is_instance_valid(att_n):
					att_names.append(str(att_n.card_data.get("name", "Attachment")))
			if not att_names.is_empty():
				footer_lines.append("Attached: " + ", ".join(att_names))
		if engine.turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_BLOCKERS and engine.combat_manager.selected_blocker != null and is_instance_valid(engine.combat_manager.selected_blocker) and bool(card.get("is_attacking")):
			footer_lines.append("Combat: " + CombatManager.get_combat_math_preview(card, engine.combat_manager.selected_blocker))

		var footer_wrap: Control = card_preview_canvas.find_child("PreviewFooterWrap", true, false) as Control
		var anim_wrap: Control = card_preview_canvas.find_child("PreviewAnimWrap", true, false) as Control
		if card_preview_footer_label:
			if footer_lines.is_empty():
				if footer_wrap: footer_wrap.visible = false
				card_preview_footer_label.text = ""
				if anim_wrap: anim_wrap.custom_minimum_size = Vector2(284, 388)
				panel.offset_top = -474
				panel.offset_bottom = -86
			else:
				var f_txt := "\n".join(footer_lines)
				card_preview_footer_label.text = f_txt
				var f_font: Font = card_preview_footer_label.get_theme_font("font")
				var f_sz: int = card_preview_footer_label.get_theme_font_size("font_size")
				var text_h: float = float(footer_lines.size()) * 18.0
				if f_font != null:
					text_h = f_font.get_multiline_string_size(f_txt, HORIZONTAL_ALIGNMENT_CENTER, 252.0, f_sz).y
				var footer_h: float = maxf(28.0, ceilf(text_h) + 16.0)
				var vp_h: float = engine.get_viewport().get_visible_rect().size.y if engine.get_viewport() else 720.0
				var max_total_h: float = maxf(420.0, vp_h - 94.0)
				var total_h: float = minf(max_total_h, 384.0 + 6.0 + footer_h)
				var clamped_footer_h: float = maxf(28.0, total_h - 390.0)
				if footer_wrap:
					footer_wrap.custom_minimum_size = Vector2(284, clamped_footer_h)
					footer_wrap.visible = true
				if anim_wrap:
					anim_wrap.custom_minimum_size = Vector2(284, total_h)
				panel.offset_top = -86.0 - total_h
				panel.offset_bottom = -86.0
		_animate_card_preview_in(panel)
		if not same_card:
			_schedule_preview_flip(card, new_cid)
	else:
		hide_card_preview()

func _animate_card_preview_in(panel: Control) -> void:
	var vbox: Control = panel.find_child("PreviewVBox", true, false) as Control
	if _preview_showing and panel.visible and panel.modulate.a > 0.85:
		return
	_preview_showing = true
	if _preview_tween != null and _preview_tween.is_valid():
		_preview_tween.kill()
	var start_alpha := panel.modulate.a if panel.visible else 0.0
	panel.visible = true
	panel.modulate.a = start_alpha
	if vbox and start_alpha < 0.1:
		vbox.position.y = 18.0
	_preview_tween = card_preview_canvas.create_tween().set_parallel(true)
	_preview_tween.tween_property(panel, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if vbox:
		_preview_tween.tween_property(vbox, "position:y", 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _on_preview_card_texture_ready(tex: Texture2D, cid: int) -> void:
	if cid != _preview_card_id or card_preview_canvas == null: return
	var panel: Control = card_preview_canvas.get_node_or_null("PreviewPanel")
	if panel and tex:
		card_preview_texture_rect.texture = tex
		_animate_card_preview_in(panel)

func hide_card_preview() -> void:
	_preview_card_id = 0
	_preview_showing = false
	_reset_preview_flip_state()
	if card_preview_canvas == null: return
	var panel: Control = card_preview_canvas.get_node_or_null("PreviewPanel")
	if not panel or not panel.visible: return
	var vbox: Control = panel.find_child("PreviewVBox", true, false) as Control
	if _preview_tween != null and _preview_tween.is_valid():
		_preview_tween.kill()
	_preview_tween = card_preview_canvas.create_tween().set_parallel(true)
	_preview_tween.tween_property(panel, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	if vbox:
		_preview_tween.tween_property(vbox, "position:y", 18.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_preview_tween.chain().tween_callback(func():
		if is_instance_valid(panel) and not _preview_showing:
			panel.visible = false
			if is_instance_valid(vbox): vbox.position.y = 0.0
	)


func show_mulligan_ui() -> void:
	hide_mulligan_ui()
	mulligan_canvas = CanvasLayer.new()
	mulligan_canvas.name = "MulliganHUD"
	mulligan_canvas.layer = 90
	engine.add_child(mulligan_canvas)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_bottom", 210)
	margin.anchor_left = 0.5; margin.anchor_right = 0.5; margin.anchor_top = 1.0; margin.anchor_bottom = 1.0
	margin.grow_horizontal = Control.GROW_DIRECTION_BOTH
	margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	mulligan_canvas.add_child(margin)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(24, 24, 14, 14))
	margin.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	mulligan_status_label = Label.new()
	mulligan_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mulligan_status_label.add_theme_font_size_override("font_size", 14)
	mulligan_status_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	vbox.add_child(mulligan_status_label)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 14)
	vbox.add_child(hbox)

	mulligan_redraw_btn = Button.new()
	mulligan_redraw_btn.text = "Mulligan (Draw 7)"
	mulligan_redraw_btn.custom_minimum_size = Vector2(160, 38)
	mulligan_redraw_btn.pressed.connect(func(): engine.perform_mulligan())
	hbox.add_child(mulligan_redraw_btn)

	mulligan_keep_btn = Button.new()
	mulligan_keep_btn.text = "Keep Hand"
	mulligan_keep_btn.custom_minimum_size = Vector2(160, 38)
	var keep_style := StyleBoxFlat.new()
	keep_style.bg_color = Color(0.18, 0.36, 0.22, 0.96); keep_style.border_color = engine.UI_BORDER; keep_style.set_border_width_all(1)
	keep_style.corner_radius_top_left = 6; keep_style.corner_radius_top_right = 6; keep_style.corner_radius_bottom_left = 6; keep_style.corner_radius_bottom_right = 6
	mulligan_keep_btn.add_theme_stylebox_override("normal", keep_style)
	mulligan_keep_btn.add_theme_stylebox_override("hover", keep_style)
	mulligan_keep_btn.pressed.connect(func(): engine.confirm_keep_hand())
	hbox.add_child(mulligan_keep_btn)

	update_mulligan_ui()
	apply_custom_font(mulligan_canvas)

func update_mulligan_ui() -> void:
	if not mulligan_status_label or not is_instance_valid(mulligan_status_label): return
	if engine.mulligan_bottom_remaining > 0:
		mulligan_status_label.text = "LONDON MULLIGAN — Click %d card(s) in hand to put on bottom of library" % engine.mulligan_bottom_remaining
		if mulligan_keep_btn: mulligan_keep_btn.visible = false
		if mulligan_redraw_btn: mulligan_redraw_btn.visible = false
	else:
		var count: int = engine.mulligan_count
		if count == 0:
			mulligan_status_label.text = "OPENING HAND — Keep or Mulligan? (First Mulligan is Free)"
		elif count == 1:
			mulligan_status_label.text = "MULLIGAN #1 (Free) — Keep 7 or Mulligan again (Bottom 1)"
		else:
			mulligan_status_label.text = "MULLIGAN #%d — Keep and put %d card(s) on bottom, or Mulligan" % [count, count - 1]
		if mulligan_keep_btn: mulligan_keep_btn.visible = true
		if mulligan_redraw_btn: mulligan_redraw_btn.visible = true

func hide_mulligan_ui() -> void:
	if mulligan_canvas and is_instance_valid(mulligan_canvas):
		mulligan_canvas.queue_free()
		mulligan_canvas = null

func show_loading_screen(initial_text: String) -> void:
	if loading_canvas and loading_canvas.is_inside_tree(): return
	loading_canvas = CanvasLayer.new()
	loading_canvas.name = "LoadingScreenUI"
	loading_canvas.layer = 200
	engine.add_child(loading_canvas)

	var l_grad := Gradient.new()
	l_grad.colors = PackedColorArray([Color(0.145, 0.30, 0.58, 1.0), Color(0.085, 0.145, 0.27, 1.0), Color(0.055, 0.085, 0.155, 1.0)])
	l_grad.offsets = PackedFloat32Array([0.0, 0.52, 1.0])
	var l_tex := GradientTexture2D.new()
	l_tex.gradient = l_grad
	l_tex.fill = GradientTexture2D.FILL_RADIAL
	l_tex.fill_from = Vector2(0.5, 0.54)
	l_tex.fill_to = Vector2(0.5, 1.25)
	l_tex.width = 512; l_tex.height = 512
	var bg := TextureRect.new()
	bg.texture = l_tex
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_canvas.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_canvas.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(30, 30, 25, 25))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 15)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "PREPARING DECK & ARTWORK"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(1, 0.85, 0.4, 1))
	vbox.add_child(title)

	loading_status_label = Label.new()
	loading_status_label.text = initial_text
	loading_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_status_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(loading_status_label)

	loading_progress_bar = ProgressBar.new()
	loading_progress_bar.custom_minimum_size = Vector2(350, 24)
	loading_progress_bar.value = 0; loading_progress_bar.max_value = 100
	vbox.add_child(loading_progress_bar)

	apply_custom_font(loading_canvas)

func update_loading_progress(pct: float, status: String) -> void:
	if loading_progress_bar and is_instance_valid(loading_progress_bar):
		loading_progress_bar.value = pct
	if loading_status_label and is_instance_valid(loading_status_label):
		loading_status_label.text = status

func hide_loading_screen() -> void:
	if loading_canvas and is_instance_valid(loading_canvas):
		loading_canvas.queue_free()
		loading_canvas = null

func get_targeting_color(effect_hint: String) -> Color:
	var el := effect_hint.to_lower()
	if "damage" in el or "destroy" in el or "exile" in el or "sacrifice" in el or "counter target" in el or "-1/-1" in el or "loses " in el or "mill" in el or "discard" in el or "tap target" in el or "goad" in el or "doesn't untap" in el:
		return Color(0.98, 0.22, 0.22, 1.0)
	if "attach" in el or "equip" in el or "gain" in el or "+1/+1" in el or "untap" in el or "hexproof" in el or "indestructible" in el or "draw" in el or "connive" in el or "menace" in el or "flying" in el or "trample" in el or "lifelink" in el or "vigilance" in el or "first strike" in el or "double strike" in el or "haste" in el or "earthbend" in el:
		return Color(0.24, 0.92, 0.42, 1.0)
	return Color(0.24, 0.92, 0.42, 1.0)

func _apply_legal_target_highlights(target_req: String, source_card: Node3D, col: Color) -> void:
	if not engine: return
	var pools: Array = engine.battlefield_non_lands + engine.battlefield_lands + engine.active_stack
	for p in pools:
		if p is Node3D and is_instance_valid(p):
			if p.has_method("set_target_highlight"):
				var ok: bool = MagicRules.is_legal_target(p, target_req, engine.local_player_id, source_card) if not target_req.is_empty() else true
				p.set_target_highlight(ok, col)
			if "attachments" in p:
				for att in p.attachments:
					if is_instance_valid(att) and att.has_method("set_target_highlight"):
						var ok_a: bool = MagicRules.is_legal_target(att, target_req, engine.local_player_id, source_card) if not target_req.is_empty() else true
						att.set_target_highlight(ok_a, col)
	if "command_info_stations" in engine:
		for pid in engine.command_info_stations.keys():
			var st: Dictionary = engine.command_info_stations[pid]
			var b_mat: StandardMaterial3D = st.get("border_mat", null)
			if b_mat:
				var p_ok: bool = (not engine.is_player_eliminated(int(pid))) and (MagicRules.is_legal_target(int(pid), target_req, engine.local_player_id, source_card) if not target_req.is_empty() else true)
				if p_ok:
					b_mat.albedo_color = col
					b_mat.emission_enabled = true
					b_mat.emission = col
					b_mat.emission_energy_multiplier = 1.25

func _clear_all_target_highlights() -> void:
	if not engine: return
	for p in engine.battlefield_non_lands + engine.battlefield_lands + engine.active_stack:
		if p is Node3D and is_instance_valid(p):
			if p.has_method("set_target_highlight"): p.set_target_highlight(false)
			if "attachments" in p:
				for att in p.attachments:
					if is_instance_valid(att) and att.has_method("set_target_highlight"): att.set_target_highlight(false)
	if "command_info_stations" in engine:
		for pid in engine.command_info_stations.keys():
			var st: Dictionary = engine.command_info_stations[pid]
			var b_mat: StandardMaterial3D = st.get("border_mat", null)
			if b_mat:
				b_mat.emission_enabled = false
		if engine.has_method("refresh_command_info_stations"):
			engine.refresh_command_info_stations()

func start_generic_targeting(prompt: String, callback: Callable, target_req: String = "", source_card: Node3D = null, effect_hint: String = "") -> void:
	cancel_attachment_targeting()
	var req_l := target_req.to_lower()
	if "graveyard" in req_l or "exile" in req_l:
		var pool: Array = []
		if "graveyard" in req_l:
			pool.append_array(engine.graveyard_stack)
			for pid in [2, 3, 4]: pool.append_array(engine.player_graveyards.get(pid, []))
		else:
			pool.append_array(engine.exile_stack)
			for pid in [2, 3, 4]: pool.append_array(engine.player_exile.get(pid, []))
		var matches: Array = []
		for c in pool:
			if is_instance_valid(c) and MagicRules.is_legal_target(c, target_req, engine.local_player_id, source_card):
				matches.append(c)
		if not matches.is_empty():
			open_zone_viewer(prompt, matches, engine.local_player_id, func(chosen: Node3D):
				callback.call(chosen)
			)
			return
	active_target_callback = callback
	active_target_requirement = target_req
	active_target_source = source_card
	var eff_src := effect_hint if not effect_hint.is_empty() else (str(MagicRules.get_card_attribute(source_card.card_data, "oracle_text", "")) if source_card != null and is_instance_valid(source_card) else prompt)
	_apply_legal_target_highlights(target_req, source_card, get_targeting_color(eff_src))

	targeting_hud_canvas = CanvasLayer.new()
	targeting_hud_canvas.name = "GenericTargetingHUD"
	targeting_hud_canvas.layer = 100
	engine.add_child(targeting_hud_canvas)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_top", 70)
	margin.anchor_left = 0.5; margin.anchor_right = 0.5; margin.grow_horizontal = Control.GROW_DIRECTION_BOTH
	targeting_hud_canvas.add_child(margin)

	var panel := PanelContainer.new()
	margin.add_child(panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	panel.add_child(hbox)

	var lbl := Label.new()
	lbl.text = prompt.to_upper()
	hbox.add_child(lbl)

	var cancel_t_btn := Button.new()
	cancel_t_btn.text = "✕ Cancel"
	cancel_t_btn.custom_minimum_size = Vector2(92, 34)
	cancel_t_btn.pressed.connect(func():
		cancel_attachment_targeting()
		if engine and engine.mana_system and engine.mana_system.has_method("undo_recent_mana_taps"):
			var u_cnt: int = engine.mana_system.undo_recent_mana_taps()
			if u_cnt > 0:
				show_toast("Cast cancelled — untapped %d mana source(s)" % u_cnt, Color(0.65, 0.88, 1.0, 1.0))
	)
	hbox.add_child(cancel_t_btn)
	apply_custom_font(targeting_hud_canvas)

func select_target(target_object) -> void:
	if active_target_callback.is_valid():
		if not active_target_requirement.is_empty():
			var safe_src: Node3D = active_target_source if (active_target_source != null and is_instance_valid(active_target_source)) else null
			if not MagicRules.is_legal_target(target_object, active_target_requirement, engine.local_player_id, safe_src):
				show_toast("Not a legal target (%s)" % active_target_requirement, Color(0.98, 0.35, 0.30, 1.0))
				return
		var cb := active_target_callback
		cancel_attachment_targeting()
		cb.call(target_object)
	else:
		cancel_attachment_targeting()

func start_attachment_targeting(attachment_card: Node3D) -> void:
	if not attachment_card: return
	cancel_attachment_targeting()

	targeting_attachment = attachment_card
	if attachment_card.has_method("set_highlight"): attachment_card.set_highlight(true)
	var att_req := "creature you control"
	if "parsed_abilities" in attachment_card and not str(attachment_card.parsed_abilities.get("enchant_target", "")).is_empty():
		att_req = str(attachment_card.parsed_abilities.get("enchant_target", "creature"))
	_apply_legal_target_highlights(att_req, attachment_card, Color(0.24, 0.92, 0.42, 1.0))

	targeting_hud_canvas = CanvasLayer.new()
	targeting_hud_canvas.name = "AttachmentTargetingHUD"
	targeting_hud_canvas.layer = 100
	engine.add_child(targeting_hud_canvas)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_top", 70)
	margin.anchor_left = 0.5; margin.anchor_right = 0.5; margin.grow_horizontal = Control.GROW_DIRECTION_BOTH
	targeting_hud_canvas.add_child(margin)

	var panel := PanelContainer.new()
	margin.add_child(panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	panel.add_child(hbox)

	var lbl := Label.new()
	lbl.text = "TARGET CREATURE TO ATTACH/EQUIP [%s]" % attachment_card.card_data.get("name", "Card").to_upper()
	hbox.add_child(lbl)

	var cancel_a_btn := Button.new()
	cancel_a_btn.text = "✕ Cancel"
	cancel_a_btn.custom_minimum_size = Vector2(92, 34)
	cancel_a_btn.pressed.connect(func(): cancel_attachment_targeting())
	hbox.add_child(cancel_a_btn)
	apply_custom_font(targeting_hud_canvas)

func cancel_attachment_targeting() -> void:
	_clear_all_target_highlights()
	if targeting_attachment and is_instance_valid(targeting_attachment) and targeting_attachment.has_method("set_highlight"):
		targeting_attachment.set_highlight(false)
	targeting_attachment = null
	active_target_callback = Callable()
	active_target_requirement = ""
	active_target_source = null
	if targeting_hud_canvas and is_instance_valid(targeting_hud_canvas):
		targeting_hud_canvas.queue_free()
		targeting_hud_canvas = null

var _discard_complete_cb: Callable = Callable()

func open_discard_choice(amount: int, on_complete: Callable = Callable()) -> void:
	if amount <= 0 or engine.hand_cards.is_empty():
		if on_complete.is_valid(): on_complete.call(false)
		return
	_discard_complete_cb = on_complete
	if engine: engine.set_meta("last_discarded_nonland_count", 0)
	discard_remaining = mini(amount, engine.hand_cards.size())
	if search_canvas and is_instance_valid(search_canvas):
		search_canvas.queue_free(); search_canvas = null
	open_zone_viewer("CHOOSE %d CARD(S) TO DISCARD" % discard_remaining, engine.hand_cards, engine.local_player_id)

func open_zone_viewer(zone_title: String, zone_cards: Array, zone_owner_id: int = 1, on_card_chosen: Callable = Callable()) -> void:
	zone_menus.open_zone_viewer(zone_title, zone_cards, zone_owner_id, on_card_chosen)
func open_token_spawner() -> void:
	zone_menus.open_token_spawner()
func get_legal_sacrifice_candidates(card_node: Node3D, cost_l: String) -> Array[Node3D]:
	return zone_menus.get_legal_sacrifice_candidates(card_node, cost_l)
func open_activated_abilities_menu(card_node: Node3D) -> void:
	zone_menus.open_activated_abilities_menu(card_node)
func open_counter_manager(card_node: Node3D) -> void:
	zone_menus.open_counter_manager(card_node)
func open_put_from_hand_on_library(count: int, to_bottom: bool = false) -> void:
	if count <= 0 or engine.hand_cards.is_empty(): return
	var remaining := mini(count, engine.hand_cards.size())
	var dest_lbl := "BOTTOM" if to_bottom else "TOP"
	var title_str := "PUT %d CARD(S) FROM HAND ON %s OF LIBRARY" % [remaining, dest_lbl]
	open_zone_viewer(title_str, engine.hand_cards, engine.local_player_id, func(chosen_c: Node3D):
		if is_instance_valid(chosen_c):
			if to_bottom: engine.zone_manager.move_to_bottom_library(chosen_c)
			else: engine.zone_manager.move_to_top_library(chosen_c)
		if remaining - 1 > 0 and not engine.hand_cards.is_empty():
			call_deferred("open_put_from_hand_on_library", remaining - 1, to_bottom)
	)

var _choice_popup_queue: Array[Dictionary] = []

func open_choice_popup(title_text: String, choice_labels: Array, on_chosen: Callable) -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var existing := engine.get_node_or_null("GenericChoiceUI")
	if existing and is_instance_valid(existing) and not existing.is_queued_for_deletion():
		_choice_popup_queue.append({"title": title_text, "labels": choice_labels.duplicate(), "cb": on_chosen})
		return

	var popup := CanvasLayer.new()
	popup.name = "GenericChoiceUI"
	popup.layer = 110
	popup.tree_exited.connect(func():
		if is_instance_valid(engine) and engine.has_method("resume_gameplay_after_decision"):
			engine.call_deferred("resume_gameplay_after_decision")
		if not _choice_popup_queue.is_empty() and is_instance_valid(engine):
			var nxt: Dictionary = _choice_popup_queue.pop_front()
			call_deferred("open_choice_popup", str(nxt["title"]), nxt["labels"], nxt["cb"])
	)
	popup.add_to_group("dismissible_popup")
	engine.add_child(popup)

	var bg_overlay := ColorRect.new()
	bg_overlay.color = Color(0, 0, 0, 0.72)
	bg_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	bg_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(bg_overlay)
	bg_overlay.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
			engine.handle_escape_or_backdrop_cancel()
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var vp_sz_c := engine.get_viewport().get_visible_rect().size
	var max_w := minf(420.0, vp_sz_c.x - 24.0)
	var max_h := minf(540.0, vp_sz_c.y - 32.0)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(40, 40, 16, 16))
	panel.custom_minimum_size = Vector2(minf(340.0, max_w), 0.0)
	center.add_child(panel)

	var outer_v := VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 10)
	panel.add_child(outer_v)

	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(minf(300.0, max_w - 32.0), 0.0)
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	outer_v.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var est_h := mini(int(max_h - 90.0), choice_labels.size() * 52 + 8)
	scroll.custom_minimum_size = Vector2(minf(310.0, max_w - 28.0), maxi(54, est_h))
	outer_v.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vbox)

	for i in range(choice_labels.size()):
		var idx := i
		var btn := Button.new()
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.custom_minimum_size = Vector2(0, 42)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = str(choice_labels[i])
		btn.pressed.connect(func():
			popup.queue_free()
			on_chosen.call(idx)
		)
		vbox.add_child(btn)
		if i == 0: btn.call_deferred("grab_focus")

	var has_decline := choice_labels.size() >= 2 and "decline" in str(choice_labels[1]).to_lower()
	if not has_decline:
		var cancel_c_btn := Button.new()
		cancel_c_btn.text = "Cancel"
		cancel_c_btn.custom_minimum_size = Vector2(0, 36)
		cancel_c_btn.pressed.connect(func(): popup.queue_free())
		outer_v.add_child(cancel_c_btn)

	apply_custom_font(popup)

func open_face_choice_popup(_card_node: Node3D, title_text: String, options: Array, on_selected: Callable) -> void:
	var existing := engine.get_node_or_null("FaceChoiceUI")
	if existing: existing.queue_free()

	var popup := Control.new()
	popup.name = "FaceChoiceUI"
	popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	engine.add_child(popup)

	var bg_overlay := ColorRect.new()
	bg_overlay.color = Color(0, 0, 0, 0.7)
	bg_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(bg_overlay)
	bg_overlay.gui_input.connect(func(event):
		if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed): engine.handle_escape_or_backdrop_cancel()
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(40, 40, 16, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	vbox.add_child(title)

	for opt in options:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(360, 44)
		btn.text = opt["label"]
		btn.pressed.connect(func():
			popup.queue_free()
			on_selected.call(opt)
		)
		vbox.add_child(btn)

	apply_custom_font(popup)

func show_mana_choice_popup(card_node: Node3D, colors: Array) -> void:
	var existing_popup := engine.get_node_or_null("ManaPopupUI")
	if existing_popup: existing_popup.queue_free()

	var spawn_pos: Vector3 = card_node.global_position if (card_node and is_instance_valid(card_node)) else engine.central_stack_anchor.global_position
	var card_id: int = card_node.get_instance_id() if (card_node and is_instance_valid(card_node)) else 0

	var popup := Control.new()
	popup.name = "ManaPopupUI"
	popup.set_meta("cancel_untap_card_id", card_id)
	popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	engine.add_child(popup)

	var bg_overlay := ColorRect.new()
	bg_overlay.color = Color(0, 0, 0, 0.65)
	bg_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(bg_overlay)

	bg_overlay.gui_input.connect(func(event):
		if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
			engine.handle_escape_or_backdrop_cancel()
	)

	var center_container := CenterContainer.new()
	center_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center_container)

	var panel := PanelContainer.new()
	center_container.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 15)
	panel.add_child(vbox)

	var label := Label.new()
	label.text = "ADD MANA"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(label)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 10)
	vbox.add_child(hbox)

	for color in colors:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(50, 50)
		if engine.MANA_ICONS.has(color):
			var tex: Texture2D = load(engine.MANA_ICONS[color])
			if tex: btn.icon = tex; btn.expand_icon = true
		if btn.icon == null: btn.text = "{" + color + "}"

		btn.pressed.connect(func():
			engine.mana_pool[color] += 1
			engine.event_ledger.log_event(GameEventLedger.EventType.MANA_ADDED, {"color": color, "amount": 1})
			var c_ref := instance_from_id(card_id) as Node3D if card_id != 0 else null
			var anim_tgt: Variant = spawn_pos
			if c_ref and is_instance_valid(c_ref):
				anim_tgt = c_ref
			engine.spawn_mana_produced_animation(anim_tgt, [color])
			update_mana_ui()
			popup.queue_free()
		)
		hbox.add_child(btn)

	apply_custom_font(popup)

func show_mana_ability_popup(card_node: Node3D, abilities: Array[Dictionary]) -> void:
	match_dialogs.show_mana_ability_popup(card_node, abilities)
func open_etb_creature_type_popup(card_node: Node3D, candidate_types: Array[String], callback: Callable) -> void:
	var popup := CanvasLayer.new()
	popup.layer = 105
	popup.add_to_group("dismissible_popup")
	engine.add_child(popup)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(420, 360)
	panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(40, 40, 16, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var c_name: String = str(card_node.card_data.get("name", "Card")) if is_instance_valid(card_node) else "Card"
	var title := Label.new()
	title.text = "CHOOSE CREATURE TYPE (%s)" % c_name.to_upper()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45, 1.0))
	vbox.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(380, 260)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)

	for ct in candidate_types:
		var btn := Button.new()
		btn.text = ct
		btn.custom_minimum_size = Vector2(175, 36)
		btn.pressed.connect(func():
			popup.queue_free()
			if callback.is_valid(): callback.call(ct)
		)
		grid.add_child(btn)

	apply_custom_font(popup)

func toggle_controller_help() -> void:
	if controller_help_canvas and is_instance_valid(controller_help_canvas):
		controller_help_canvas.queue_free()
		controller_help_canvas = null
		return

	controller_help_canvas = CanvasLayer.new()
	controller_help_canvas.name = "ControllerHelpUI"
	controller_help_canvas.layer = 120
	engine.add_child(controller_help_canvas)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	controller_help_canvas.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(520.0, engine.get_viewport().get_visible_rect().size.x - 24.0), 0)
	panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(40, 40, 16, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "XBOX CONTROLLER CONTROLS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(1, 0.85, 0.4, 1))
	vbox.add_child(title)

	var body := Label.new()
	body.text = """Left Stick: Move Virtual Cursor
Right Stick: Pan Camera
LT + Right Stick (Up/Down): Zoom In / Out
RT + Right Stick: Free Look (Turn / Tilt)
R3 (Right Stick Click): Reset Camera Home
A: Play / Tap / Select / Click UI
B: Cancel / Close Menu / Clear Blocker
X: Declare Attacker (Combat) / Abilities Menu
RB (Combat) / Tab: Cycle Next Attacker
LB (Combat) / Shift+A (Key): Cycle Attack Target
Y: Confirm / Pass Priority / Next Phase
LB / RB: Open Graveyard / Open Exile
L3 (Left Stick Click): Untap Card or All
Back / View: Toggle Help"""
	body.add_theme_font_size_override("font_size", 13)
	body.add_theme_color_override("font_color", Color(0.9, 0.94, 1.0, 1))
	vbox.add_child(body)

	var close_btn := Button.new()
	close_btn.text = "Close (B / View)"
	close_btn.pressed.connect(func(): toggle_controller_help())
	vbox.add_child(close_btn)

	apply_custom_font(controller_help_canvas)

func open_x_stepper_popup(card_name: String, mana_cost: String, max_x: int, on_confirmed: Callable) -> void:
	var existing := engine.get_node_or_null("XStepperUI")
	if existing: existing.queue_free()

	var popup := Control.new()
	popup.name = "XStepperUI"
	popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_to_group("dismissible_popup")
	engine.add_child(popup)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(bg)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
			engine.handle_escape_or_backdrop_cancel()
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(40, 40, 16, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "CHOOSE X FOR %s (%s)" % [card_name.to_upper(), mana_cost]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	vbox.add_child(title)

	var state := {"x": mini(1, max_x)}
	var step_row := HBoxContainer.new()
	step_row.alignment = BoxContainer.ALIGNMENT_CENTER
	step_row.add_theme_constant_override("separation", 12)
	vbox.add_child(step_row)

	var val_lbl := Label.new()
	val_lbl.text = "X = %d" % state["x"]
	val_lbl.custom_minimum_size = Vector2(90, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.add_theme_font_size_override("font_size", 20)

	var minus_btn := Button.new()
	minus_btn.text = "-"
	minus_btn.custom_minimum_size = Vector2(44, 40)
	minus_btn.pressed.connect(func():
		state["x"] = maxi(0, int(state["x"]) - 1)
		val_lbl.text = "X = %d" % state["x"]
	)
	step_row.add_child(minus_btn)
	step_row.add_child(val_lbl)

	var plus_btn := Button.new()
	plus_btn.text = "+"
	plus_btn.custom_minimum_size = Vector2(44, 40)
	plus_btn.pressed.connect(func():
		state["x"] = mini(max_x, int(state["x"]) + 1)
		val_lbl.text = "X = %d" % state["x"]
	)
	step_row.add_child(plus_btn)

	var max_btn := Button.new()
	max_btn.text = "Max (%d)" % max_x
	max_btn.custom_minimum_size = Vector2(90, 40)
	max_btn.pressed.connect(func():
		state["x"] = max_x
		val_lbl.text = "X = %d" % state["x"]
	)
	step_row.add_child(max_btn)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_row)

	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(110, 38)
	cancel_btn.pressed.connect(func(): popup.queue_free())
	btn_row.add_child(cancel_btn)

	var cast_btn := Button.new()
	cast_btn.text = "Confirm X"
	cast_btn.custom_minimum_size = Vector2(140, 38)
	cast_btn.pressed.connect(func():
		var chosen := int(state["x"])
		popup.queue_free()
		on_confirmed.call(chosen)
	)
	btn_row.add_child(cast_btn)

	apply_custom_font(popup)

func open_modal_choice_popup(card_name: String, choose_count: int, allow_repeat: bool, modes: Array, on_confirmed: Callable) -> void:
	var existing := engine.get_node_or_null("ModalChoiceUI")
	if existing: existing.queue_free()

	var popup := Control.new()
	popup.name = "ModalChoiceUI"
	popup.tree_exited.connect(func():
		if is_instance_valid(engine) and engine.has_method("resume_gameplay_after_decision"):
			engine.call_deferred("resume_gameplay_after_decision")
	)
	popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_to_group("dismissible_popup")
	engine.add_child(popup)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(bg)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
			engine.handle_escape_or_backdrop_cancel()
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(40, 40, 16, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "CHOOSE %d MODE(S) — %s" % [choose_count, card_name.to_upper()]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	vbox.add_child(title)

	var selected_modes: Array[String] = []
	var confirm_btn: Button = null
	if choose_count > 1:
		confirm_btn = Button.new()
	if confirm_btn:
		confirm_btn.text = "Confirm (0/%d)" % choose_count
		confirm_btn.disabled = true
		confirm_btn.custom_minimum_size = Vector2(150, 36)
	var mode_buttons: Array[Button] = []

	for i in range(modes.size()):
		var m_txt := str(modes[i])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(440, 42)
		btn.text = m_txt
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.pressed.connect(func():
			if choose_count == 1:
				popup.queue_free()
				on_confirmed.call(m_txt)
				return
			if not allow_repeat and (m_txt in selected_modes):
				selected_modes.erase(m_txt)
			elif selected_modes.size() < choose_count:
				selected_modes.append(m_txt)
			for j in range(mode_buttons.size()):
				var base_t := str(modes[j])
				var cnt := selected_modes.count(base_t)
				mode_buttons[j].text = ("[%dx] " % cnt + base_t) if cnt > 0 else base_t
			if confirm_btn:
				confirm_btn.disabled = (selected_modes.size() != choose_count)
				confirm_btn.text = "Confirm (%d/%d)" % [selected_modes.size(), choose_count]
		)
		vbox.add_child(btn)
		mode_buttons.append(btn)

	var action_row := HBoxContainer.new()
	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	action_row.add_theme_constant_override("separation", 12)
	vbox.add_child(action_row)

	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(110, 36)
	cancel_btn.pressed.connect(func(): popup.queue_free())
	action_row.add_child(cancel_btn)

	if confirm_btn:
		confirm_btn.pressed.connect(func():
			var joined := "\n".join(selected_modes)
			popup.queue_free()
			on_confirmed.call(joined)
		)
		action_row.add_child(confirm_btn)

	apply_custom_font(popup)

func refresh_commander_damage_labels() -> void:
	for pid in cmd_dmg_labels.keys():
		var lbl: Label = cmd_dmg_labels[pid]
		if not is_instance_valid(lbl): continue
		var cmd_map: Dictionary = engine.commander_damage.get(pid, {})
		var parts: Array[String] = []
		for cmd_card in cmd_map.keys():
			var amt := int(cmd_map[cmd_card])
			if amt > 0 and is_instance_valid(cmd_card):
				parts.append("%s: %d" % [str(cmd_card.card_data.get("name", "Cmd")).split(" ")[0], amt])
		if parts.is_empty():
			lbl.visible = false
		else:
			lbl.text = "Cmd Dmg — " + ", ".join(parts)
			lbl.visible = true

func toggle_match_log() -> void:
	match_dialogs.toggle_match_log()
func open_scry_surveil_popup(is_surveil: bool, top_cards: Array) -> void:
	if top_cards.is_empty(): return
	var existing := engine.get_node_or_null("ScrySurveilUI")
	if existing: existing.queue_free()

	var popup := Control.new()
	popup.name = "ScrySurveilUI"
	popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	engine.add_child(popup)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.75)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(40, 40, 16, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var mode_name := "SURVEIL" if is_surveil else "SCRY"
	var dest_name := "Graveyard" if is_surveil else "Bottom"
	var title := Label.new()
	title.text = "%s %d — Click cards to toggle Top vs. %s" % [mode_name, top_cards.size(), dest_name]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	vbox.add_child(title)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	vbox.add_child(row)

	var decisions := {}
	for c in top_cards:
		decisions[c] = "top"
		var card_col := VBoxContainer.new()
		card_col.add_theme_constant_override("separation", 6)
		row.add_child(card_col)

		var tex_rect := TextureRect.new()
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.custom_minimum_size = Vector2(180, 250)
		var tex: Texture2D = engine._get_card_texture(c)
		if tex: tex_rect.texture = tex
		card_col.add_child(tex_rect)

		var toggle_btn := Button.new()
		toggle_btn.text = "Keep on Top"
		toggle_btn.custom_minimum_size = Vector2(180, 34)
		toggle_btn.pressed.connect(func():
			if decisions[c] == "top":
				decisions[c] = "away"
				toggle_btn.text = "Put in %s" % dest_name
			else:
				decisions[c] = "top"
				toggle_btn.text = "Keep on Top"
		)
		card_col.add_child(toggle_btn)

	var confirm_btn := Button.new()
	confirm_btn.text = "Confirm %s" % mode_name.capitalize()
	confirm_btn.custom_minimum_size = Vector2(200, 38)
	confirm_btn.pressed.connect(func():
		popup.queue_free()
		for c in top_cards:
			if not is_instance_valid(c): continue
			if decisions[c] == "away":
				engine.library_stack.erase(c)
				if is_surveil:
					engine._on_card_to_graveyard(c)
				else:
					engine.zone_manager.move_to_bottom_library(c)
			else:
				if c.has_method("setup_library"): c.setup_library()
		engine.zone_manager.update_zone_counters()
	)
	vbox.add_child(confirm_btn)
	apply_custom_font(popup)

func open_audio_settings_dialog() -> void:
	match_dialogs.open_audio_settings_dialog()
func toggle_settings_menu() -> void:
	match_dialogs.toggle_settings_menu()
func show_game_over_banner(winner_pid: int) -> void:
	var existing := engine.get_node_or_null("GameOverUI")
	if existing: existing.queue_free()

	var canvas := CanvasLayer.new()
	canvas.name = "GameOverUI"
	canvas.layer = 130
	engine.add_child(canvas)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.82)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(560.0, engine.get_viewport().get_visible_rect().size.x - 24.0), 0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "MATCH COMPLETE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	vbox.add_child(title)

	var sub := Label.new()
	var w_name: String = str(engine.get_player_display_name(winner_pid)) if winner_pid > 0 else "Draw"
	var cmd_name: String = ""
	if winner_pid > 0:
		for c in engine.battlefield_non_lands + engine.command_zone_cards:
			if is_instance_valid(c) and engine.get_card_owner_id(c) == winner_pid and c.has_meta("is_commander") and bool(c.get_meta("is_commander")):
				cmd_name = str(c.card_data.get("name", ""))
				break
	sub.text = ("%s wins on Turn %d!" % [w_name, engine.turn_manager.turn_number]) if winner_pid > 0 else "All players eliminated!"
	if not cmd_name.is_empty():
		sub.text += "  •  Commander: %s" % cmd_name
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 15)
	vbox.add_child(sub)

	var stats_box := VBoxContainer.new()
	stats_box.add_theme_constant_override("separation", 4)
	vbox.add_child(stats_box)
	var m_stats: Dictionary = engine.get("match_stats") if "match_stats" in engine else {}
	for pid in [1, 2, 3, 4]:
		var st: Dictionary = m_stats.get(pid, {})
		var row_lbl := Label.new()
		var p_nm: String = str(engine.get_player_display_name(pid)) if engine.has_method("get_player_display_name") else ("P%d" % pid)
		var life_v: int = int(engine.player_life.get(pid, 0))
		row_lbl.text = "%s  |  Life: %d  |  Spells: %d  |  Dmg: %d  |  Draws: %d" % [
			p_nm, life_v, int(st.get("spells_cast", 0)), int(st.get("damage_dealt", 0)), int(st.get("cards_drawn", 0))
		]
		row_lbl.add_theme_font_size_override("font_size", 13)
		if pid == winner_pid:
			row_lbl.add_theme_color_override("font_color", Color(0.55, 0.95, 0.55, 1.0))
		stats_box.add_child(row_lbl)

	if engine.get("ai_controller") != null and engine.ai_controller.has_method("get_learning_summary"):
		var learn_lbl := Label.new()
		learn_lbl.text = engine.ai_controller.get_learning_summary()
		learn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		learn_lbl.add_theme_font_size_override("font_size", 12)
		learn_lbl.add_theme_color_override("font_color", Color(0.65, 0.80, 0.95, 1.0))
		vbox.add_child(learn_lbl)

	var restart_btn := Button.new()
	restart_btn.text = "Play Again / Reselect Decks"
	restart_btn.custom_minimum_size = Vector2(0, 44)
	restart_btn.pressed.connect(func():
		canvas.queue_free()
		engine.reset_game_and_reselect_decks()
	)
	vbox.add_child(restart_btn)
	apply_custom_font(canvas)

func update_prefetch_progress(_done: int, _total: int) -> void:
	if not is_instance_valid(engine): return
	var existing := engine.get_node_or_null("PrefetchProgressUI")
	if existing:
		existing.queue_free()

func open_damage_order_popup(attacker: Node3D, blockers: Array, on_confirmed: Callable) -> void:
	var existing := engine.get_node_or_null("DamageOrderUI")
	if existing: existing.queue_free()

	var canvas := CanvasLayer.new()
	canvas.name = "DamageOrderUI"
	canvas.layer = 112
	engine.add_child(canvas)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(center)

	var vp_sz_d := engine.get_viewport().get_visible_rect().size
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(420.0, vp_sz_d.x - 32.0), 0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.text = "DAMAGE ORDER FOR %s" % str(attacker.card_data.get("name", "ATTACKER")).to_upper()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	vbox.add_child(title)

	var ordered: Array = []
	for b in blockers:
		var blk_ref: Node3D = b
		var btn := Button.new()
		btn.text = "%s (%d/%d)" % [str(blk_ref.card_data.get("name", "Blocker")), int(blk_ref.dynamic_power), int(blk_ref.dynamic_toughness)]
		btn.custom_minimum_size = Vector2(0, 38)
		btn.pressed.connect(func():
			if not (blk_ref in ordered):
				ordered.append(blk_ref)
				btn.text = "#%d: %s (%d/%d)" % [ordered.size(), str(blk_ref.card_data.get("name", "Blocker")), int(blk_ref.dynamic_power), int(blk_ref.dynamic_toughness)]
				btn.disabled = true
			if ordered.size() >= blockers.size():
				canvas.queue_free()
				on_confirmed.call(ordered)
		)
		vbox.add_child(btn)
	apply_custom_font(canvas)

func toggle_table_trackers() -> void:
	match_dialogs.toggle_table_trackers()
func show_turn_banner(pid: int, turn_num: int) -> void:
	if _turn_banner_canvas and is_instance_valid(_turn_banner_canvas):
		_turn_banner_canvas.queue_free()
	_turn_banner_canvas = CanvasLayer.new()
	_turn_banner_canvas.layer = 95
	engine.add_child(_turn_banner_canvas)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_TOP_WIDE)
	center.offset_top = 86
	center.offset_bottom = 146
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_banner_canvas.add_child(center)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var is_local: bool = (pid == engine.local_player_id)
	panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(52, 52, 12, 12))
	center.add_child(panel)

	var lbl := Label.new()
	var p_name: String = engine.get_player_display_name(pid).to_upper()
	lbl.text = ("YOUR TURN  •  TURN %d" % turn_num) if is_local else ("%s'S TURN  •  TURN %d" % [p_name, turn_num])
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 17)
	lbl.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65) if is_local else Color(1.0, 0.88, 0.50))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(lbl)

	apply_custom_font(_turn_banner_canvas)
	panel.modulate.a = 0.0
	var c_id := _turn_banner_canvas.get_instance_id()
	var tw := engine.create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 0.18)
	tw.tween_interval(1.05)
	tw.tween_property(panel, "modulate:a", 0.0, 0.32)
	tw.tween_callback(func():
		var c := instance_from_id(c_id)
		if c and is_instance_valid(c): c.queue_free()
	)


var _mp_on_close_cb: Callable = Callable()
var _mp_closing: bool = false

func open_multiplayer_lobby(on_close_cb: Callable = Callable()) -> void:
	mp_lobby.open_multiplayer_lobby(on_close_cb)
func open_trigger_order_popup(trigs: Array, callback: Callable) -> void:
	var popup := CanvasLayer.new()
	popup.name = "TriggerOrderUI"
	popup.layer = 110
	engine.add_child(popup)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var vp_sz_t := engine.get_viewport().get_visible_rect().size
	var max_w_t := minf(520.0, vp_sz_t.x - 32.0)
	var max_h_t := minf(480.0, vp_sz_t.y - 64.0)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(400.0, max_w_t), 0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "ORDER SIMULTANEOUS TRIGGERS (1ST = RESOLVES LAST)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(max_w_t - 32.0, 0.0)
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	vbox.add_child(title)

	var ordered := []
	var remaining := trigs.duplicate()

	var t_scroll := ScrollContainer.new()
	t_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	t_scroll.custom_minimum_size = Vector2(max_w_t - 24.0, minf(max_h_t - 110.0, float(maxi(64, trigs.size() * 54))))
	vbox.add_child(t_scroll)

	var list_box := VBoxContainer.new()
	list_box.add_theme_constant_override("separation", 6)
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_scroll.add_child(list_box)

	var rebuild := [Callable()]
	rebuild[0] = func():
		for ch in list_box.get_children(): ch.queue_free()
		for idx in range(remaining.size()):
			var item: Dictionary = remaining[idx]
			var p_name := str(item["perm"].card_data.get("name", "Card")) if is_instance_valid(item["perm"]) else "Card"
			var eff := str(item["trig"].get("effect_raw", "")).left(42)
			var b := Button.new()
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size = Vector2(0.0, 42.0)
			b.text = "Stack Next: %s — %s" % [p_name, eff]
			b.pressed.connect(func():
				ordered.append(item)
				remaining.remove_at(idx)
				if remaining.is_empty():
					popup.queue_free()
					if callback.is_valid(): callback.call(ordered)
				else:
					rebuild[0].call()
			)
			list_box.add_child(b)
			if idx == 0: b.call_deferred("grab_focus")
	rebuild[0].call()

	var auto_b := Button.new()
	auto_b.text = "Auto-Order Remaining"
	auto_b.pressed.connect(func():
		ordered.append_array(remaining)
		popup.queue_free()
		if callback.is_valid(): callback.call(ordered)
	)
	vbox.add_child(auto_b)
	apply_custom_font(popup)

func show_toast(msg: String, _col: Color = Color(1.0, 0.55, 0.35, 1.0)) -> void:
	if not engine: return
	var tc := CanvasLayer.new()
	tc.layer = 65
	engine.add_child(tc)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_TOP_WIDE)
	center.offset_top = 86
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tc.add_child(center)
	var pan := PanelContainer.new()
	pan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pan.add_theme_stylebox_override("panel", _make_bezier_stylebox(20, 20, 14, 14))
	center.add_child(pan)
	var lbl := Label.new()
	lbl.text = msg
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", Color(0.98, 0.89, 0.56, 1.0))
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	pan.add_child(lbl)
	_apply_custom_font_inner(tc)
	pan.modulate.a = 0.0
	var tw := engine.create_tween()
	tw.tween_property(pan, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.65)
	tw.tween_property(pan, "modulate:a", 0.0, 0.40).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		if is_instance_valid(tc): tc.queue_free()
	)

func open_scrollable_picker(title_text: String, items: Array, selected_idx: int, on_selected: Callable, return_focus_ctrl: Control = null) -> void:
	if not engine or items.is_empty(): return
	var existing := engine.get_node_or_null("ScrollablePickerUI")
	if existing and is_instance_valid(existing):
		existing.queue_free()

	var pc := CanvasLayer.new()
	pc.name = "ScrollablePickerUI"
	pc.layer = 125
	engine.add_child(pc)

	var close_picker := func():
		if is_instance_valid(pc): pc.queue_free()
		if return_focus_ctrl != null and is_instance_valid(return_focus_ctrl):
			return_focus_ctrl.call_deferred("grab_focus")

	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.0, 0.78)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			close_picker.call()
	)
	pc.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(center)

	var vp_sz := engine.get_viewport().get_visible_rect().size
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(520.0, vp_sz.x - 24.0), minf(460.0, vp_sz.y - 32.0))
	panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(40, 40, 16, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)
	var title_lbl := Label.new()
	title_lbl.text = title_text
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 16)
	title_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.44, 1.0))
	hdr.add_child(title_lbl)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(76, 36)
	close_btn.pressed.connect(close_picker)
	hdr.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	vbox.add_child(scroll)

	var list_vbox := VBoxContainer.new()
	list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(list_vbox)

	var row_norm := StyleBoxFlat.new()
	row_norm.bg_color = Color(0.11, 0.14, 0.21, 0.96)
	row_norm.border_color = Color(0.28, 0.35, 0.48, 0.85)
	row_norm.set_border_width_all(1)
	row_norm.set_corner_radius_all(8)
	row_norm.set_content_margin_all(10)

	var row_sel := StyleBoxFlat.new()
	row_sel.bg_color = Color(0.18, 0.22, 0.32, 0.98)
	row_sel.border_color = Color(0.95, 0.78, 0.35, 1.0)
	row_sel.set_border_width_all(2)
	row_sel.set_corner_radius_all(8)
	row_sel.set_content_margin_all(10)

	var focus_target: Button = null
	for idx in range(items.size()):
		var it: Dictionary = items[idx]
		var is_cur := (idx == selected_idx)
		var rb := Button.new()
		rb.text = ("✓  " + str(it.get("text", ""))) if is_cur else str(it.get("text", ""))
		rb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		rb.clip_text = true
		rb.custom_minimum_size = Vector2(0, 48)
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rb.add_theme_font_size_override("font_size", 15)
		rb.add_theme_stylebox_override("normal", row_sel if is_cur else row_norm)
		rb.add_theme_stylebox_override("hover", row_sel)
		var pick_i := idx
		rb.pressed.connect(func():
			if is_instance_valid(pc): pc.queue_free()
			on_selected.call(pick_i)
		)
		list_vbox.add_child(rb)
		if is_cur or focus_target == null:
			focus_target = rb

	var nav := Node.new()
	var nav_sc := GDScript.new()
	nav_sc.source_code = """extends Node
var on_close: Callable
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if on_close.is_valid(): on_close.call()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
		if on_close.is_valid(): on_close.call()
		get_viewport().set_input_as_handled()
"""
	nav_sc.reload()
	nav.set_script(nav_sc)
	nav.set("on_close", close_picker)
	pc.add_child(nav)

	apply_custom_font(pc)
	if focus_target != null:
		focus_target.call_deferred("grab_focus")

func show_revealed_cards_banner(revealer_pid: int, cards: Array, subtitle: String = "Revealed Cards") -> void:
	if not engine or cards.is_empty(): return
	var rc := CanvasLayer.new()
	rc.name = "RevealedCardsBanner"
	rc.layer = 96
	engine.add_child(rc)
	var ctr := CenterContainer.new()
	ctr.set_anchors_preset(Control.PRESET_TOP_WIDE)
	ctr.offset_top = 82
	ctr.offset_bottom = 320
	ctr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rc.add_child(ctr)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(20, 20, 12, 12))
	ctr.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)
	var hdr := Label.new()
	hdr.text = "%s — %s (%d)" % [engine.get_player_display_name(revealer_pid), subtitle, cards.size()]
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 14)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42, 1.0))
	vbox.add_child(hdr)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(minf(920.0, float(cards.size()) * 130.0 + 24.0), 178)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)
	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 10)
	scroll.add_child(hbox)
	for c_n in cards:
		if not is_instance_valid(c_n): continue
		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(118, 166)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var tex: Texture2D = engine._get_card_texture(c_n)
		if tex: tr.texture = tex
		apply_rounded_card_shader(tr)
		hbox.add_child(tr)
	apply_custom_font(rc)
	panel.gui_input.connect(func(ev):
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
			if is_instance_valid(rc): rc.queue_free()
	)
	rc.create_tween().tween_interval(3.4).finished.connect(func():
		if is_instance_valid(rc): rc.queue_free()
	)

func open_look_and_pick_popup(top_cards: Array, pick_count: int = 1, dest_zone: String = "hand", rest_zone: String = "bottom", filter_type: String = "", is_optional: bool = false, owner_id: int = 1) -> void:
	if top_cards.is_empty() or not engine: return
	var lc := CanvasLayer.new()
	lc.name = "LookAndPickUI"
	lc.tree_exited.connect(func():
		if is_instance_valid(engine) and engine.has_method("resume_gameplay_after_decision"):
			engine.call_deferred("resume_gameplay_after_decision")
	)
	lc.layer = 55
	engine.add_child(lc)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.78)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	lc.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	lc.add_child(center)

	var panel := PanelContainer.new()
	var vp_sz := engine.get_viewport().get_visible_rect().size
	panel.custom_minimum_size = Vector2(minf(980.0, vp_sz.x - 32.0), minf(470.0, vp_sz.y - 40.0))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	var f_lbl := (" %s" % filter_type.to_upper()) if not filter_type.is_empty() else ""
	title.text = "REVEALED TOP %d — CHOOSE UP TO %d%s TO PUT ON %s" % [top_cards.size(), pick_count, f_lbl, dest_zone.to_upper()]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	vbox.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(minf(940.0, vp_sz.x - 64.0), 300)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 12)
	scroll.add_child(hbox)

	var chosen: Array = []
	var finalize_pick := func():
		if is_instance_valid(lc): lc.queue_free()
		for c_node in top_cards:
			if not is_instance_valid(c_node): continue
			if c_node in chosen:
				if dest_zone == "battlefield":
					engine.zone_manager.move_to_battlefield_from_zone(c_node, owner_id, false)
				else:
					var gt: Transform3D = c_node.global_transform
					c_node.reparent(engine.hand_container, true)
					c_node.global_transform = gt
					engine.hand_cards.append(c_node)
					engine.zone_manager.update_hand_positions(true)
			else:
				if rest_zone == "graveyard":
					engine.zone_manager.move_to_graveyard(c_node)
				else:
					engine.zone_manager.move_to_bottom_library(c_node)
		engine.zone_manager.update_zone_counters()
		engine.refresh_playable_card_glows()

	var matching_cnt: int = 0
	for c_node in top_cards:
		var c_vbox := VBoxContainer.new()
		c_vbox.add_theme_constant_override("separation", 8)
		hbox.add_child(c_vbox)

		var tex_rect := TextureRect.new()
		tex_rect.custom_minimum_size = Vector2(160, 224)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var card_tex: Texture2D = engine._get_card_texture(c_node)
		if card_tex: tex_rect.texture = card_tex
		apply_rounded_card_shader(tex_rect)
		c_vbox.add_child(tex_rect)

		var is_match: bool = filter_type.is_empty() or (filter_type in MagicRules.get_card_type_line(c_node.card_data).to_lower())
		if is_match: matching_cnt += 1
		var pick_btn := Button.new()
		pick_btn.custom_minimum_size = Vector2(160, 36)
		if is_match:
			pick_btn.text = "Put on Battlefield" if dest_zone == "battlefield" else "Put in Hand"
			pick_btn.pressed.connect(func():
				if c_node in chosen: return
				chosen.append(c_node)
				pick_btn.disabled = true
				pick_btn.text = "Selected"
				if chosen.size() >= pick_count:
					finalize_pick.call()
			)
		else:
			pick_btn.text = "Not %s" % filter_type.capitalize()
			pick_btn.disabled = true
			tex_rect.modulate = Color(0.55, 0.55, 0.62, 0.80)
		c_vbox.add_child(pick_btn)

	if is_optional or matching_cnt < pick_count:
		var done_btn := Button.new()
		done_btn.text = "Confirm (Put Rest in %s)" % rest_zone.capitalize()
		done_btn.custom_minimum_size = Vector2(260, 40)
		done_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		done_btn.pressed.connect(func(): finalize_pick.call())
		vbox.add_child(done_btn)

	apply_custom_font(lc)

func open_discard_to_hand_size_popup(discard_count: int, max_hand_size: int, on_confirmed: Callable) -> void:
	if not engine or engine.hand_cards.is_empty():
		on_confirmed.call([])
		return
	var dc_layer := CanvasLayer.new()
	dc_layer.name = "DiscardHandSizeUI"
	dc_layer.tree_exited.connect(func():
		if is_instance_valid(engine) and engine.has_method("resume_gameplay_after_decision"):
			engine.call_deferred("resume_gameplay_after_decision")
	)
	dc_layer.layer = 58
	engine.add_child(dc_layer)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.80)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	dc_layer.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dc_layer.add_child(center)

	var panel := PanelContainer.new()
	var vp_sz := engine.get_viewport().get_visible_rect().size
	panel.custom_minimum_size = Vector2(minf(860.0, vp_sz.x - 28.0), minf(480.0, vp_sz.y - 36.0))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "CLEANUP — DISCARD %d CARD(S) TO MAX HAND SIZE (%d)" % [discard_count, max_hand_size]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	vbox.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	scroll.add_child(hbox)

	var selected: Array = []
	var confirm_btn := Button.new()
	confirm_btn.text = "Confirm Discard (0/%d)" % discard_count
	confirm_btn.disabled = true
	confirm_btn.custom_minimum_size = Vector2(220, 40)

	for c_node in engine.hand_cards:
		if not is_instance_valid(c_node): continue
		var c_vbox := VBoxContainer.new()
		c_vbox.add_theme_constant_override("separation", 6)
		hbox.add_child(c_vbox)

		var tex_rect := TextureRect.new()
		tex_rect.custom_minimum_size = Vector2(145, 202)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var card_tex: Texture2D = c_node.get_active_texture() if c_node.has_method("get_active_texture") else null
		if card_tex: tex_rect.texture = card_tex
		c_vbox.add_child(tex_rect)

		var sel_btn := Button.new()
		sel_btn.text = "Keep"
		sel_btn.custom_minimum_size = Vector2(145, 36)
		sel_btn.pressed.connect(func():
			if c_node in selected:
				selected.erase(c_node)
				sel_btn.text = "Keep"
			elif selected.size() < discard_count:
				selected.append(c_node)
				sel_btn.text = "Discard"
			confirm_btn.disabled = (selected.size() != discard_count)
			confirm_btn.text = "Confirm Discard (%d/%d)" % [selected.size(), discard_count]
		)
		c_vbox.add_child(sel_btn)

	var btn_center := CenterContainer.new()
	vbox.add_child(btn_center)
	confirm_btn.pressed.connect(func():
		if is_instance_valid(dc_layer): dc_layer.queue_free()
		on_confirmed.call(selected)
	)
	btn_center.add_child(confirm_btn)
	apply_custom_font(dc_layer)

var player_preview_panel: PanelContainer = null
var player_preview_label: RichTextLabel = null
var _player_preview_tween: Tween = null
var _player_preview_showing: bool = false

func show_player_station_preview(pid: int) -> void:
	if engine and engine.has_method("is_table_interaction_blocked") and engine.is_table_interaction_blocked():
		hide_player_station_preview()
		return
	if not engine or not card_preview_canvas: return
	if player_preview_panel == null or not is_instance_valid(player_preview_panel):
		player_preview_panel = PanelContainer.new()
		player_preview_panel.name = "PlayerStationPreview"
		player_preview_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		player_preview_panel.anchor_left = 1.0; player_preview_panel.anchor_right = 1.0
		player_preview_panel.anchor_top = 0.5; player_preview_panel.anchor_bottom = 0.5
		player_preview_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		player_preview_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
		player_preview_panel.offset_left = -395; player_preview_panel.offset_right = -12
		player_preview_panel.offset_top = -170; player_preview_panel.offset_bottom = 170
		player_preview_panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(44, 44, 16, 16))
		card_preview_canvas.add_child(player_preview_panel)

		player_preview_label = RichTextLabel.new()
		player_preview_label.bbcode_enabled = true
		player_preview_label.fit_content = true
		player_preview_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		player_preview_panel.add_child(player_preview_label)
		apply_custom_font(player_preview_panel)

	var p_name: String = engine.get_player_display_name(pid)
	var is_act: bool = engine.turn_manager != null and engine.turn_manager.active_player_id == pid
	var cur_life: int = int(engine.player_life.get(pid, 40))
	var lines: Array[String] = []
	lines.append("[b][color=#FFD866]%s[/color][/b]%s" % [p_name, "  [color=#59F28C](Active Turn)[/color]" if is_act else ""])
	lines.append("Life: [b]%s[/b]" % ("DEAD" if cur_life <= 0 else str(cur_life)))

	var statuses: Array[String] = []
	if engine.monarch_player_id == pid: statuses.append("👑 Monarch")
	if engine.initiative_player_id == pid: statuses.append("🧭 Initiative")
	if not engine.battlefield_day_night.is_empty():
		statuses.append("☀ Day" if engine.battlefield_day_night == "Day" else "🌙 Night")
	for ps in engine.player_statuses.get(pid, []):
		statuses.append(str(ps))
	var d_info: Dictionary = engine.player_dungeons.get(pid, {})
	if not d_info.is_empty():
		statuses.append("🏰 %s (Room %d)" % [str(d_info.get("name", "Dungeon")), int(d_info.get("room", 1))])
	if not statuses.is_empty():
		lines.append("\n[color=#8CE6FF]Statuses:[/color] " + ", ".join(statuses))

	var p_cnts: Dictionary = engine.player_counters.get(pid, {})
	var cnt_parts: Array[String] = []
	for ck in p_cnts.keys():
		var cv: int = int(p_cnts[ck])
		if cv > 0:
			var extra := "/10" if str(ck) == "poison" else ""
			cnt_parts.append("%s: %d%s" % [str(ck).capitalize(), cv, extra])
	if not cnt_parts.is_empty():
		lines.append("[color=#FFB86C]Counters:[/color] " + ", ".join(cnt_parts))

	var cmd_map: Dictionary = engine.commander_damage.get(pid, {})
	var cmd_parts: Array[String] = []
	for cmd_c in cmd_map.keys():
		var amt := int(cmd_map[cmd_c])
		if amt > 0 and is_instance_valid(cmd_c):
			cmd_parts.append("%s: %d/21" % [str(cmd_c.card_data.get("name", "Cmd")), amt])
	if not cmd_parts.is_empty():
		lines.append("\n[color=#FF7777]Commander Damage:[/color]\n  " + "\n  ".join(cmd_parts))

	var hand_cnt: int = engine.hand_cards.size() if pid == engine.local_player_id else (engine.player_hands.get(pid, []) as Array).size()
	var gy_cnt: int = engine.graveyard_stack.size() if pid == engine.local_player_id else (engine.player_graveyards.get(pid, []) as Array).size()
	var ex_cnt: int = engine.exile_stack.size() if pid == engine.local_player_id else (engine.player_exile.get(pid, []) as Array).size()
	var land_cnt := 0
	var creat_cnt := 0
	for lp in engine.battlefield_lands:
		if is_instance_valid(lp) and engine.get_card_controller_id(lp) == pid: land_cnt += 1
	for np in engine.battlefield_non_lands:
		if is_instance_valid(np) and engine.get_card_controller_id(np) == pid and MagicRules.is_creature(np.card_data): creat_cnt += 1
	lines.append("\n[color=#B8C4D8]Zones:[/color] Hand %d · Lands %d · Creatures %d · GY %d · Exile %d" % [hand_cnt, land_cnt, creat_cnt, gy_cnt, ex_cnt])

	player_preview_label.text = "\n".join(lines)
	if _player_preview_tween and _player_preview_tween.is_running():
		_player_preview_tween.kill()
	if not _player_preview_showing or not player_preview_panel.visible:
		player_preview_panel.modulate.a = 0.0
	player_preview_panel.visible = true
	_player_preview_showing = true
	_player_preview_tween = player_preview_panel.create_tween()
	_player_preview_tween.tween_property(player_preview_panel, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func hide_player_station_preview() -> void:
	if player_preview_panel and is_instance_valid(player_preview_panel):
		_player_preview_showing = false
		if _player_preview_tween and _player_preview_tween.is_running():
			_player_preview_tween.kill()
		if not player_preview_panel.visible:
			return
		_player_preview_tween = player_preview_panel.create_tween()
		_player_preview_tween.tween_property(player_preview_panel, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_player_preview_tween.tween_callback(func():
			if not _player_preview_showing and is_instance_valid(player_preview_panel):
				player_preview_panel.visible = false
		)


var _dice_banner_canvas: CanvasLayer = null

func show_dice_roll_banner(msg: String, btn_text: String = "", on_btn: Callable = Callable()) -> void:
	if not (_dice_banner_canvas and is_instance_valid(_dice_banner_canvas)):
		_dice_banner_canvas = CanvasLayer.new()
		_dice_banner_canvas.name = "DiceRollBannerUI"
		_dice_banner_canvas.layer = 108
		engine.add_child(_dice_banner_canvas)

		var panel := PanelContainer.new()
		panel.name = "BannerPanel"
		panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
		var half_w := clampf(engine.get_viewport().get_visible_rect().size.x * 0.44, 150.0, 310.0)
		panel.offset_left = -half_w; panel.offset_right = half_w
		panel.offset_top = 52; panel.offset_bottom = 112
		panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(40, 40, 16, 16))
		_dice_banner_canvas.add_child(panel)

		var vbox := VBoxContainer.new()
		vbox.name = "BannerVBox"
		vbox.add_theme_constant_override("separation", 10)
		panel.add_child(vbox)

		var lbl := Label.new()
		lbl.name = "BannerLbl"
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.add_theme_color_override("font_color", Color(0.92, 0.80, 0.46, 1.0))
		vbox.add_child(lbl)

		var act_btn := Button.new()
		act_btn.name = "BannerBtn"
		act_btn.custom_minimum_size = Vector2(240, 40)
		act_btn.add_theme_stylebox_override("normal", _make_bezier_stylebox(22, 22, 6, 6))
		act_btn.add_theme_stylebox_override("hover", _make_bezier_stylebox(22, 22, 6, 6, Color(1.35, 1.40, 1.55, 1.0)))
		act_btn.visible = false
		vbox.add_child(act_btn)
		apply_custom_font(_dice_banner_canvas)

	var lbl_n := _dice_banner_canvas.get_node_or_null("BannerPanel/BannerVBox/BannerLbl") as Label
	if lbl_n:
		lbl_n.text = msg
	var btn_n := _dice_banner_canvas.get_node_or_null("BannerPanel/BannerVBox/BannerBtn") as Button
	if btn_n:
		for conn in btn_n.pressed.get_connections():
			btn_n.pressed.disconnect(conn["callable"])
		if btn_text.is_empty():
			btn_n.visible = false
		else:
			btn_n.text = btn_text
			btn_n.visible = true
			btn_n.disabled = false
			btn_n.pressed.connect(func():
				btn_n.disabled = true
				if on_btn.is_valid():
					on_btn.call()
			)

func hide_dice_roll_banner() -> void:
	if _dice_banner_canvas and is_instance_valid(_dice_banner_canvas):
		_dice_banner_canvas.queue_free()
	_dice_banner_canvas = null

func open_first_player_choice_popup(active_pids: Array[int], on_roll_d20: Callable, on_select_player: Callable) -> void:
	var existing := engine.get_node_or_null("FirstPlayerChoiceUI")
	if existing: existing.queue_free()

	var popup := CanvasLayer.new()
	popup.name = "FirstPlayerChoiceUI"
	popup.layer = 112
	engine.add_child(popup)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_bezier_stylebox(40, 40, 16, 16))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "WHO GOES FIRST?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.96, 0.80, 0.36, 1.0))
	vbox.add_child(title)

	var roll_btn_style := _make_bezier_stylebox(22, 22, 6, 6, Color(1.15, 1.25, 1.55, 1.0))

	var roll_btn := Button.new()
	roll_btn.text = "Roll 20-Sided Dice (d20)"
	roll_btn.custom_minimum_size = Vector2(340, 48)
	roll_btn.add_theme_stylebox_override("normal", roll_btn_style)
	roll_btn.add_theme_stylebox_override("hover", roll_btn_style)
	roll_btn.add_theme_color_override("font_color", Color(0.98, 0.86, 0.48, 1.0))
	roll_btn.pressed.connect(func():
		popup.queue_free()
		if on_roll_d20.is_valid():
			on_roll_d20.call()
	)
	vbox.add_child(roll_btn)

	var sep := HSeparator.new()
	vbox.add_child(sep)

	var sub := Label.new()
	sub.text = "Or Select Starting Player:"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color(0.75, 0.82, 0.94, 1.0))
	vbox.add_child(sub)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	vbox.add_child(grid)

	var p_btn_style := StyleBoxFlat.new()
	p_btn_style.bg_color = Color(0.14, 0.22, 0.38, 0.95)
	p_btn_style.border_color = Color(0.55, 0.68, 0.92, 0.75)
	p_btn_style.set_border_width_all(1)
	p_btn_style.set_corner_radius_all(10)

	for pid in active_pids:
		var p_cap := pid
		var pb := Button.new()
		pb.text = "P%d — %s" % [p_cap, engine.get_player_display_name(p_cap)]
		pb.custom_minimum_size = Vector2(165, 40)
		pb.add_theme_stylebox_override("normal", p_btn_style)
		pb.add_theme_stylebox_override("hover", p_btn_style)
		pb.pressed.connect(func():
			popup.queue_free()
			if on_select_player.is_valid():
				on_select_player.call(p_cap)
		)
		grid.add_child(pb)

	apply_custom_font(popup)



func open_proliferate_popup(candidates: Array, on_confirmed: Callable) -> void:
	var existing := engine.get_node_or_null("ProliferateUI")
	if existing: existing.queue_free()

	var popup := CanvasLayer.new()
	popup.name = "ProliferateUI"
	popup.layer = 112
	engine.add_child(popup)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.72)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var vp_sz_p := engine.get_viewport().get_visible_rect().size
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(460.0, vp_sz_p.x - 32.0), 0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "PROLIFERATE — CHOOSE PERMANENTS & PLAYERS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.55, 0.92, 1.0, 1.0))
	vbox.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(420, 240)
	vbox.add_child(scroll)

	var list_box := VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 6)
	scroll.add_child(list_box)

	var checks: Array[Dictionary] = []
	for cand in candidates:
		var cb := CheckBox.new()
		cb.text = str(cand.get("label", "Target"))
		cb.button_pressed = bool(cand.get("default_selected", true))
		list_box.add_child(cb)
		checks.append({"cb": cb, "cand": cand})

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_row)

	var confirm_btn := Button.new()
	confirm_btn.text = "Proliferate Selected"
	confirm_btn.custom_minimum_size = Vector2(180, 40)
	confirm_btn.pressed.connect(func():
		var chosen: Array = []
		for item in checks:
			if (item["cb"] as CheckBox).button_pressed:
				chosen.append(item["cand"])
		popup.queue_free()
		on_confirmed.call(chosen)
	)
	btn_row.add_child(confirm_btn)

	var none_btn := Button.new()
	none_btn.text = "None"
	none_btn.custom_minimum_size = Vector2(90, 40)
	none_btn.pressed.connect(func():
		popup.queue_free()
		on_confirmed.call([])
	)
	btn_row.add_child(none_btn)

	apply_custom_font(popup)

func open_commander_damage_matrix() -> void:
	zone_menus.open_commander_damage_matrix()
func open_card_zoom_popup(card_node: Node3D) -> void:
	zone_menus.open_card_zoom_popup(card_node)
