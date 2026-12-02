class_name HUDManager
extends Node

class ScrollableSelectButton extends Button:
	signal item_selected(index: int)
	var _hud: HUDManager = null
	var _picker_title: String = "SELECT OPTION"
	var _items: Array[Dictionary] = []
	var selected: int = -1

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
		text = str(_items[selected].get("text", "")) + "  ▾"

	func _on_pressed() -> void:
		if _hud == null or _items.is_empty(): return
		_hud.open_scrollable_picker(_picker_title, _items, selected, func(chosen_idx: int):
			select(chosen_idx)
			item_selected.emit(chosen_idx)
			if is_instance_valid(self):
				call_deferred("grab_focus")
		, self)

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

var targeting_attachment: Node3D = null
var active_target_callback: Callable = Callable()
var active_target_requirement: String = ""
var active_target_source: Node3D = null

func setup(main_engine: Node) -> void:
	engine = main_engine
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

func apply_custom_font(node: Node) -> void:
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
			var bf := StyleBoxFlat.new()
			bf.bg_color = Color(0.24, 0.28, 0.38, 0.96)
			bf.border_color = Color(1.0, 0.85, 0.35, 1.0)
			bf.set_border_width_all(2)
			bf.corner_radius_top_left = 8; bf.corner_radius_top_right = 8
			bf.corner_radius_bottom_left = 8; bf.corner_radius_bottom_right = 8
			node.add_theme_stylebox_override("focus", bf)

	if node is PanelContainer and not node.has_theme_stylebox_override("panel"):
		var ps := StyleBoxFlat.new()
		ps.bg_color = engine.UI_BACKGROUND
		ps.border_color = engine.UI_BORDER
		ps.set_border_width_all(1)
		ps.corner_radius_top_left = 10; ps.corner_radius_top_right = 10
		ps.corner_radius_bottom_left = 10; ps.corner_radius_bottom_right = 10
		ps.content_margin_left = 14; ps.content_margin_right = 14
		ps.content_margin_top = 12; ps.content_margin_bottom = 12
		node.add_theme_stylebox_override("panel", ps)
	elif node is Button and not node.has_theme_stylebox_override("normal"):
		var bn := StyleBoxFlat.new()
		bn.bg_color = Color(0.14, 0.16, 0.21, 0.95)
		bn.border_color = Color(0.75, 0.62, 0.32, 0.85)
		bn.set_border_width_all(1)
		bn.corner_radius_top_left = 7; bn.corner_radius_top_right = 7
		bn.corner_radius_bottom_left = 7; bn.corner_radius_bottom_right = 7
		bn.content_margin_left = 12; bn.content_margin_right = 12
		bn.content_margin_top = 6; bn.content_margin_bottom = 6
		var bh := bn.duplicate()
		bh.bg_color = Color(0.22, 0.25, 0.33, 0.98)
		bh.border_color = Color(0.95, 0.80, 0.40, 1.0)
		var bp := bn.duplicate()
		bp.bg_color = Color(0.10, 0.12, 0.16, 1.0)
		var bd := bn.duplicate()
		bd.bg_color = Color(0.10, 0.10, 0.12, 0.6)
		bd.border_color = Color(0.35, 0.35, 0.40, 0.4)
		node.add_theme_stylebox_override("normal", bn)
		node.add_theme_stylebox_override("hover", bh)
		node.add_theme_stylebox_override("pressed", bp)
		node.add_theme_stylebox_override("disabled", bd)
		node.add_theme_color_override("font_color", Color(0.95, 0.94, 0.88, 1.0))
		node.add_theme_color_override("font_hover_color", Color(1.0, 0.92, 0.60, 1.0))

	for child in node.get_children():
		apply_custom_font(child)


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
	if is_ready:
		setup_phase_hud()
	setup_touch_action_bar()

func setup_touch_action_bar() -> void:
	if touch_bar_canvas and is_instance_valid(touch_bar_canvas):
		touch_bar_canvas.queue_free()
		touch_bar_canvas = null
	if not touch_controls_enabled or not game_setup_complete: return

	touch_bar_canvas = CanvasLayer.new()
	touch_bar_canvas.name = "TouchActionBarHUD"
	touch_bar_canvas.layer = 40
	engine.add_child(touch_bar_canvas)

	var safe := DisplayServer.get_display_safe_area()
	var win_sz := DisplayServer.window_get_size()
	var left_pad := maxi(16, safe.position.x + 8)
	var bot_pad := maxi(16, (win_sz.y - (safe.position.y + safe.size.y)) + 12) if win_sz.y > 0 else 16

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", left_pad)
	margin.add_theme_constant_override("margin_bottom", bot_pad)
	margin.anchor_left = 0.0; margin.anchor_right = 0.0; margin.anchor_top = 1.0; margin.anchor_bottom = 1.0
	margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	touch_bar_canvas.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	margin.add_child(hbox)

	var gy_btn := Button.new()
	gy_btn.text = "💀 GY"
	gy_btn.custom_minimum_size = Vector2(74, 48)
	gy_btn.pressed.connect(func():
		open_zone_viewer("%s's Graveyard" % engine.get_player_display_name(engine.local_player_id), engine.graveyard_stack, engine.local_player_id)
	)
	hbox.add_child(gy_btn)

	var ex_btn := Button.new()
	ex_btn.text = "🌀 Exile"
	ex_btn.custom_minimum_size = Vector2(82, 48)
	ex_btn.pressed.connect(func():
		open_zone_viewer("%s's Exile" % engine.get_player_display_name(engine.local_player_id), engine.exile_stack, engine.local_player_id)
	)
	hbox.add_child(ex_btn)

	var lib_btn := Button.new()
	lib_btn.text = "📖 Lib"
	lib_btn.custom_minimum_size = Vector2(78, 48)
	lib_btn.pressed.connect(func():
		open_zone_viewer("Library (Tutor)", engine.library_stack)
	)
	hbox.add_child(lib_btn)

	var untap_btn := Button.new()
	untap_btn.text = "↺ Untap"
	untap_btn.custom_minimum_size = Vector2(88, 48)
	untap_btn.pressed.connect(func():
		if engine.turn_manager.is_local_player_turn():
			engine.zone_manager.untap_all(engine.local_player_id)
	)
	hbox.add_child(untap_btn)

	var trk_btn := Button.new()
	trk_btn.text = "🎲 Track"
	trk_btn.custom_minimum_size = Vector2(88, 48)
	trk_btn.pressed.connect(func(): toggle_table_trackers())
	hbox.add_child(trk_btn)

	var undo_t_btn := Button.new()
	undo_t_btn.text = "↩ Undo"
	undo_t_btn.custom_minimum_size = Vector2(86, 48)
	undo_t_btn.pressed.connect(func():
		if engine.has_method("undo_last_action"): engine.undo_last_action()
	)
	hbox.add_child(undo_t_btn)

	var cam_btn := Button.new()
	cam_btn.text = "📷 Cam"
	cam_btn.custom_minimum_size = Vector2(82, 48)
	cam_btn.pressed.connect(func():
		if engine.camera and engine.camera.has_method("reset_to_home"):
			engine.camera.reset_to_home()
	)
	hbox.add_child(cam_btn)

	apply_custom_font(touch_bar_canvas)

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
	var style := StyleBoxFlat.new()
	style.bg_color = engine.UI_BACKGROUND; style.border_color = engine.UI_BORDER; style.set_border_width_all(1)
	style.corner_radius_top_left = 6; style.corner_radius_top_right = 6; style.corner_radius_bottom_left = 6; style.corner_radius_bottom_right = 6
	style.content_margin_left = 15; style.content_margin_right = 15; style.content_margin_top = 10; style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", style)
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

	var cmd_dmg_btn := Button.new()
	cmd_dmg_btn.text = "⚔ Cmd Dmg"
	cmd_dmg_btn.custom_minimum_size = Vector2(120, 30)
	cmd_dmg_btn.add_theme_font_size_override("font_size", 12)
	cmd_dmg_btn.pressed.connect(func(): open_commander_damage_matrix())
	vbox.add_child(cmd_dmg_btn)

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
	var style := StyleBoxFlat.new()
	style.bg_color = engine.UI_BACKGROUND; style.border_color = engine.UI_BORDER; style.set_border_width_all(1)
	style.corner_radius_top_left = 8; style.corner_radius_top_right = 8; style.corner_radius_bottom_left = 8; style.corner_radius_bottom_right = 8
	style.content_margin_left = 15; style.content_margin_right = 15; style.content_margin_top = 10; style.content_margin_bottom = 10
	mana_panel_container.add_theme_stylebox_override("panel", style)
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
	stack_margin.add_theme_constant_override("margin_top", 80)
	stack_margin.add_theme_constant_override("margin_left", 20)
	stack_margin.set_anchors_preset(Control.PRESET_TOP_LEFT)
	mana_canvas.add_child(stack_margin)

	stack_panel_container = PanelContainer.new()
	stack_panel_container.custom_minimum_size = Vector2(280, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = engine.UI_BACKGROUND; style.border_color = engine.UI_BORDER; style.set_border_width_all(1)
	style.corner_radius_top_left = 8; style.corner_radius_top_right = 8; style.corner_radius_bottom_left = 8; style.corner_radius_bottom_right = 8
	style.content_margin_left = 12; style.content_margin_right = 12; style.content_margin_top = 8; style.content_margin_bottom = 8
	stack_panel_container.add_theme_stylebox_override("panel", style)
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

	var resolve_top_btn := Button.new()
	resolve_top_btn.text = "Resolve Top"
	resolve_top_btn.add_theme_font_size_override("font_size", 11)
	resolve_top_btn.pressed.connect(func(): engine.resolve_top_stack_card())
	header_hbox.add_child(resolve_top_btn)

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

func update_stack_ui() -> void:
	if not stack_panel_container or not stack_list_vbox: return

	for child in stack_list_vbox.get_children():
		child.queue_free()

	var count: int = engine.active_stack.size()
	if count == 0:
		stack_panel_container.visible = false
		return

	stack_panel_container.visible = true
	stack_header_label.text = "THE STACK (%d)" % count
	stack_list_vbox.visible = not stack_panel_collapsed

	for i in range(count - 1, -1, -1):
		var item = engine.active_stack[i]
		var row_panel := PanelContainer.new()
		var r_style := StyleBoxFlat.new()
		r_style.bg_color = Color(0.16, 0.18, 0.24, 0.9) if i == count - 1 else Color(0.11, 0.12, 0.16, 0.85)
		r_style.border_color = Color(0.4, 0.75, 1.0, 0.7) if i == count - 1 else Color(0.3, 0.32, 0.4, 0.5)
		r_style.set_border_width_all(1)
		r_style.corner_radius_top_left = 5; r_style.corner_radius_top_right = 5; r_style.corner_radius_bottom_left = 5; r_style.corner_radius_bottom_right = 5
		r_style.content_margin_left = 8; r_style.content_margin_right = 8; r_style.content_margin_top = 4; r_style.content_margin_bottom = 4
		row_panel.add_theme_stylebox_override("panel", r_style)

		var row_hbox := HBoxContainer.new()
		row_hbox.add_theme_constant_override("separation", 6)
		row_panel.add_child(row_hbox)

		var info_vbox := VBoxContainer.new()
		info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_hbox.add_child(info_vbox)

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

		var name_lbl := Label.new()
		name_lbl.text = "%d. %s" % [i + 1, item_name]
		name_lbl.add_theme_font_size_override("font_size", 12)
		name_lbl.add_theme_color_override("font_color", Color(0.95, 0.95, 1.0, 1.0))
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



		var insp_btn := Button.new()
		insp_btn.text = "👁"
		insp_btn.custom_minimum_size = Vector2(28, 28)
		insp_btn.tooltip_text = "Inspect spell/ability & highlight target"
		insp_btn.add_theme_font_size_override("font_size", 12)
		var item_cap = item
		insp_btn.pressed.connect(func(): open_stack_inspector_popup(item_cap))
		row_hbox.add_child(insp_btn)

		stack_list_vbox.add_child(row_panel)

	apply_custom_font(stack_list_vbox)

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
	var p_style := StyleBoxFlat.new()
	p_style.bg_color = Color(0.07, 0.08, 0.12, 0.96); p_style.border_color = Color(0.95, 0.80, 0.38, 1.0); p_style.set_border_width_all(2)
	p_style.corner_radius_top_left = 10; p_style.corner_radius_top_right = 10; p_style.corner_radius_bottom_left = 10; p_style.corner_radius_bottom_right = 10
	p_style.content_margin_left = 16; p_style.content_margin_right = 16; p_style.content_margin_top = 12; p_style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", p_style)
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
	var phase_style := StyleBoxFlat.new()
	phase_style.bg_color = engine.UI_BACKGROUND; phase_style.border_color = engine.UI_BORDER; phase_style.set_border_width_all(1)
	phase_style.corner_radius_top_left = 10; phase_style.corner_radius_top_right = 10; phase_style.corner_radius_bottom_left = 10; phase_style.corner_radius_bottom_right = 10
	phase_style.content_margin_left = 16; phase_style.content_margin_right = 16; phase_style.content_margin_top = 8; phase_style.content_margin_bottom = 8
	phase_panel.add_theme_stylebox_override("panel", phase_style)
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

		var s := StyleBoxFlat.new()
		s.corner_radius_top_left = 5; s.corner_radius_top_right = 5; s.corner_radius_bottom_left = 5; s.corner_radius_bottom_right = 5
		if is_current:
			s.bg_color = Color(0.28, 0.24, 0.12, 1.0); s.border_color = Color(1.0, 0.85, 0.35, 1.0); s.set_border_width_all(2)
			btn.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55, 1.0))
		elif has_stop:
			s.bg_color = Color(0.22, 0.16, 0.08, 0.95); s.border_color = Color(1.0, 0.65, 0.15, 0.95); s.set_border_width_all(1)
			btn.add_theme_color_override("font_color", Color(1.0, 0.72, 0.25, 1.0))
		else:
			s.bg_color = Color(0.12, 0.13, 0.17, 0.85); s.border_color = Color(0.28, 0.3, 0.38, 0.6); s.set_border_width_all(1)
			btn.add_theme_color_override("font_color", Color(0.75, 0.78, 0.85, 1.0))
		btn.add_theme_stylebox_override("normal", s)
		btn.add_theme_stylebox_override("hover", s)

	if yield_turn_btn:
		var is_yielding: bool = bool(tm.pass_until_my_turn)
		yield_turn_btn.text = "⏭ Yielding" if is_yielding else "⏭ Yield"
		var ys := StyleBoxFlat.new()
		ys.corner_radius_top_left = 5; ys.corner_radius_top_right = 5; ys.corner_radius_bottom_left = 5; ys.corner_radius_bottom_right = 5
		if is_yielding:
			ys.bg_color = Color(0.18, 0.34, 0.24, 0.98); ys.border_color = Color(0.45, 0.92, 0.55, 1.0); ys.set_border_width_all(2)
		else:
			ys.bg_color = Color(0.12, 0.13, 0.17, 0.85); ys.border_color = Color(0.28, 0.3, 0.38, 0.6); ys.set_border_width_all(1)
		yield_turn_btn.add_theme_stylebox_override("normal", ys)
		yield_turn_btn.add_theme_stylebox_override("hover", ys)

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

func setup_card_preview_ui() -> void:
	card_preview_canvas = CanvasLayer.new()
	card_preview_canvas.name = "CardPreviewUI"
	engine.add_child(card_preview_canvas)

	var panel := PanelContainer.new()
	panel.name = "PreviewPanel"
	panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.custom_minimum_size = Vector2(280, 0)
	panel.offset_left = -300; panel.offset_right = -20; panel.offset_top = -480; panel.offset_bottom = -90

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = engine.UI_BACKGROUND; panel_style.border_color = engine.UI_BORDER; panel_style.set_border_width_all(1)
	panel_style.corner_radius_top_left = 10; panel_style.corner_radius_top_right = 10; panel_style.corner_radius_bottom_left = 10; panel_style.corner_radius_bottom_right = 10
	panel_style.content_margin_left = 10; panel_style.content_margin_right = 10; panel_style.content_margin_top = 10; panel_style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", panel_style)
	card_preview_canvas.add_child(panel)

	var preview_vbox := VBoxContainer.new()
	preview_vbox.name = "PreviewVBox"
	preview_vbox.add_theme_constant_override("separation", 2)
	panel.add_child(preview_vbox)

	card_preview_texture_rect = TextureRect.new()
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
	preview_vbox.add_child(card_preview_texture_rect)

	card_preview_footer_label = Label.new()
	card_preview_footer_label.name = "PreviewFooter"
	card_preview_footer_label.custom_minimum_size = Vector2(256, 0)
	card_preview_footer_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_preview_footer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_preview_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_preview_footer_label.add_theme_font_size_override("font_size", 12)
	card_preview_footer_label.add_theme_color_override("font_color", Color(0.88, 0.94, 1.0, 1))
	card_preview_footer_label.visible = false
	preview_vbox.add_child(card_preview_footer_label)

	apply_custom_font(card_preview_canvas)
	panel.visible = false

func show_card_preview(card: Node3D) -> void:
	if card_preview_canvas == null: return
	var panel: Control = card_preview_canvas.get_node_or_null("PreviewPanel")
	if not panel: return
	_preview_card_id = card.get_instance_id()
	var tex: Texture2D = engine._get_card_texture(card)
	if tex == null and card.has_method("_fetch_face_texture"):
		var cid := card.get_instance_id()
		if card.has_signal("card_texture_ready") and not card.card_texture_ready.is_connected(_on_preview_card_texture_ready):
			card.card_texture_ready.connect(_on_preview_card_texture_ready.bind(cid), CONNECT_ONE_SHOT)
		card._fetch_face_texture(int(card.get("active_face_index")) if card.get("active_face_index") != null else 0)
	if tex:
		card_preview_texture_rect.texture = tex
		var status_parts: Array[String] = []
		if MagicRules.is_creature(card.card_data) and card.is_on_battlefield and bool(card.get("has_summoning_sickness")) and not (card.has_method("has_keyword") and bool(card.has_keyword("haste"))):
			status_parts.append("Summoning Sickness")
		for kw in ["flying", "first strike", "double strike", "deathtouch", "lifelink", "trample", "vigilance", "haste", "reach", "menace", "hexproof", "indestructible", "ward", "defender", "flash"]:
			if card.has_method("has_keyword") and bool(card.has_keyword(kw)):
				status_parts.append(kw.capitalize())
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
		if engine.turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_BLOCKERS and engine.combat_manager.selected_blocker != null and is_instance_valid(engine.combat_manager.selected_blocker) and bool(card.get("is_attacking")):
			footer_lines.append("Combat: " + CombatManager.get_combat_math_preview(card, engine.combat_manager.selected_blocker))

		if card_preview_footer_label:
			if footer_lines.is_empty():
				card_preview_footer_label.visible = false
				card_preview_footer_label.text = ""
				panel.custom_minimum_size = Vector2(280, 384)
				panel.offset_top = -474
				panel.offset_bottom = -90
			else:
				card_preview_footer_label.text = "\n".join(footer_lines)
				card_preview_footer_label.visible = true
				panel.custom_minimum_size = Vector2(280, 0)
				panel.offset_top = -510
				panel.offset_bottom = -90
		panel.visible = true
	else:
		panel.visible = false

func _on_preview_card_texture_ready(tex: Texture2D, cid: int) -> void:
	if cid != _preview_card_id or card_preview_canvas == null: return
	var panel: Control = card_preview_canvas.get_node_or_null("PreviewPanel")
	if panel and tex:
		card_preview_texture_rect.texture = tex
		panel.visible = true

func hide_card_preview() -> void:
	_preview_card_id = 0
	if card_preview_canvas == null: return
	var panel: Control = card_preview_canvas.get_node_or_null("PreviewPanel")
	if panel: panel.visible = false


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
	var style := StyleBoxFlat.new()
	style.bg_color = engine.UI_BACKGROUND; style.border_color = engine.UI_BORDER; style.set_border_width_all(2)
	style.corner_radius_top_left = 10; style.corner_radius_top_right = 10; style.corner_radius_bottom_left = 10; style.corner_radius_bottom_right = 10
	style.content_margin_left = 20; style.content_margin_right = 20; style.content_margin_top = 12; style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)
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

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.85)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_canvas.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_canvas.add_child(center)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.11, 0.14, 0.95); style.border_color = Color(0.85, 0.7, 0.35, 0.8); style.set_border_width_all(1)
	style.corner_radius_top_left = 12; style.corner_radius_top_right = 12; style.corner_radius_bottom_left = 12; style.corner_radius_bottom_right = 12
	style.content_margin_left = 30; style.content_margin_right = 30; style.content_margin_top = 25; style.content_margin_bottom = 25
	panel.add_theme_stylebox_override("panel", style)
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
	cancel_t_btn.pressed.connect(func(): cancel_attachment_targeting())
	hbox.add_child(cancel_t_btn)
	apply_custom_font(targeting_hud_canvas)

func select_target(target_object) -> void:
	if active_target_callback.is_valid():
		if not active_target_requirement.is_empty():
			if not MagicRules.is_legal_target(target_object, active_target_requirement, engine.local_player_id, active_target_source):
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
	if zone_cards.is_empty() or (search_canvas and search_canvas.is_inside_tree()): return

	search_canvas = CanvasLayer.new()
	search_canvas.layer = 100
	engine.add_child(search_canvas)

	var bg_overlay := ColorRect.new()
	bg_overlay.color = Color(0, 0, 0, 0.75)
	bg_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	search_canvas.add_child(bg_overlay)
	bg_overlay.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed:
			search_canvas.queue_free()
			search_canvas = null
	)

	var center_container := CenterContainer.new()
	center_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	search_canvas.add_child(center_container)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1000, 700)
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
		search_canvas.queue_free()
		search_canvas = null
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
				discard_remaining = maxi(0, discard_remaining - 1)
				if discard_remaining <= 0 or engine.hand_cards.is_empty():
					if search_canvas and is_instance_valid(search_canvas):
						search_canvas.queue_free(); search_canvas = null
					if _discard_complete_cb.is_valid():
						var cb_ref := _discard_complete_cb
						_discard_complete_cb = Callable()
						cb_ref.call(true)
					engine.sync_network_state()
				else:
					title_lbl.text = "CHOOSE %d MORE CARD(S) TO DISCARD" % discard_remaining
			)
		elif on_card_chosen.is_valid():
			btn.tooltip_text = "Click to select this card"
			btn.pressed.connect(func():
				if search_canvas and is_instance_valid(search_canvas):
					search_canvas.queue_free(); search_canvas = null
				on_card_chosen.call(card_node)
			)
		elif zone_title.begins_with("Library"):
			btn.pressed.connect(func(): engine._on_tutor_card_selected(card_node))
		elif "Exile" in zone_title and zone_owner_id == engine.local_player_id and bool(card_node.get("is_on_adventure")):
			btn.tooltip_text = "Click to cast Creature from Adventure (Exile)"
			btn.pressed.connect(func():
				search_canvas.queue_free(); search_canvas = null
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
					search_canvas.queue_free(); search_canvas = null
					engine.cast_from_graveyard(card_node, "flashback", fb_cost, 0)
				)
			elif not esc_cost.is_empty():
				btn.tooltip_text = "Click to Escape (%s, Exile %d other cards)" % [esc_cost, esc_exile]
				btn.pressed.connect(func():
					search_canvas.queue_free(); search_canvas = null
					engine.cast_from_graveyard(card_node, "escape", esc_cost, esc_exile)
				)
			elif not un_cost.is_empty():
				btn.tooltip_text = "Click to Unearth (%s)" % un_cost
				btn.pressed.connect(func():
					search_canvas.queue_free(); search_canvas = null
					engine.cast_from_graveyard(card_node, "unearth", un_cost, 0)
				)
			else:
				var kw_c_gy: Dictionary = pa.get("kw_costs", {})
				var gy_mode := ""
				var gy_cost := ""
				for m_k in ["scavenge", "embalm", "eternalize", "encore", "disturb", "harmonize", "mayhem"]:
					var mc := str(kw_c_gy.get(m_k, ""))
					if not mc.is_empty():
						gy_mode = m_k; gy_cost = mc; break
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
						search_canvas.queue_free(); search_canvas = null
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

	apply_custom_font(search_canvas)
	search_input.grab_focus()

func open_token_spawner() -> void:
	if token_canvas and token_canvas.is_inside_tree(): return

	token_canvas = CanvasLayer.new()
	token_canvas.layer = 100
	engine.add_child(token_canvas)

	var bg_overlay := ColorRect.new()
	bg_overlay.color = Color(0, 0, 0, 0.75)
	bg_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	token_canvas.add_child(bg_overlay)

	bg_overlay.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed: token_canvas.queue_free(); token_canvas = null
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	token_canvas.add_child(center)

	var panel := PanelContainer.new()
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = engine.UI_BACKGROUND; panel_style.border_color = engine.UI_BORDER; panel_style.set_border_width_all(2)
	panel_style.corner_radius_top_left = 10; panel_style.corner_radius_top_right = 10; panel_style.corner_radius_bottom_left = 10; panel_style.corner_radius_bottom_right = 10
	panel_style.content_margin_left = 24; panel_style.content_margin_right = 24; panel_style.content_margin_top = 20; panel_style.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", panel_style)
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
		token_canvas.queue_free(); token_canvas = null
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
		btn.pressed.connect(func(): engine._spawn_new_token(token_data); token_canvas.queue_free(); token_canvas = null)
		grid.add_child(btn)

	apply_custom_font(token_canvas)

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
			popup.queue_free()
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var panel := PanelContainer.new()
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "ACTIVATED ABILITIES — %s" % card_node.card_data.get("name", "").to_upper()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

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
		btn.pressed.connect(func():
			popup.queue_free()
			if "X" in d_str.to_upper():
				open_x_stepper_popup(str(card_node.card_data.get("name", "Planeswalker")), "[-X] Loyalty", cur_loy, func(x_val: int):
					card_node.modify_named_counter("loyalty", -x_val)
					card_node.loyalty_activated_this_turn = true
					if engine.has_method("refresh_playable_card_glows"): engine.refresh_playable_card_glows()
					var sub_ab: Dictionary = loy_ab.duplicate()
					sub_ab["effect_raw"] = OracleParser.substitute_x_in_text(eff_raw, x_val)
					engine._push_ability_to_stack(card_node, sub_ab, "Loyalty [-%d]" % x_val)
				)
			else:
				card_node.modify_named_counter("loyalty", delta_val)
				card_node.loyalty_activated_this_turn = true
				if engine.has_method("refresh_playable_card_glows"): engine.refresh_playable_card_glows()
				engine._push_ability_to_stack(card_node, loy_ab, "Loyalty [%s]" % d_str)
		)
		vbox.add_child(btn)

	for ab in abilities:
		var cost_raw: String = ab.get("cost_raw", "")
		var effect_raw: String = ab.get("effect_raw", "")
		var sorcery_only: bool = bool(ab.get("sorcery_only", false))
		var target_req: String = str(ab.get("target_requirement", ""))
		var btn := Button.new()
		btn.text = ("Equip %s: %s" % [cost_raw, effect_raw]) if bool(ab.get("is_equip", false)) else ("%s: %s" % [cost_raw, effect_raw])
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
					show_toast("Not enough legal targets (%d needed, %d available)" % [req_cnt, avail_cnt])
					return

			var mana_cost := ""
			for m in engine.MANA_COST_REGEX.search_all(cost_raw):
				var sym: String = m.get_string(1).to_upper()
				if sym != "T" and sym != "Q":
					mana_cost += "{" + sym + "}"

			popup.queue_free()

			var finalize_with_sac = func(chosen_tgt: Variant, sac_perm: Node3D):
				if needs_tap and card_node.is_tapped: return
				if needs_tap_enchanted and (ench_host == null or not is_instance_valid(ench_host) or ench_host.is_tapped): return
				var eff_lower := effect_raw.to_lower()
				if "add " in eff_lower:
					var m_abs := OracleParser.parse_mana_abilities(card_node.card_data, card_node)
					if not m_abs.is_empty():
						if m_abs.size() == 1 and m_abs[0].get("colors", []).size() <= 1:
							var cols0: Array = m_abs[0].get("colors", [])
							engine.add_mana_from_ability(card_node, m_abs[0], str(cols0[0]) if not cols0.is_empty() else "")
						else:
							show_mana_ability_popup(card_node, m_abs)
						return
				if not mana_cost.is_empty() and not engine.can_pay_and_drain_cost(mana_cost, engine.local_player_id, {"is_activated": true}): return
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
				if "add " in eff_lower:
					for m in engine.MANA_SYMBOL_REGEX.search_all(effect_raw.to_upper()):
						var c: String = m.get_string(1)
						if engine.mana_pool.has(c):
							engine.mana_pool[c] += 1
							engine.spawn_mana_produced_animation(card_node, [c])
					update_mana_ui()
				else:
					if engine and engine.turn_manager:
						var ak := "act_cnt_%d_%s" % [int(engine.turn_manager.turn_number), cost_raw]
						card_node.set_meta(ak, int(card_node.get_meta(ak) if card_node.has_meta(ak) else 0) + 1)
					engine._finalize_push_ability_to_stack(card_node, ab, "Activated", chosen_tgt)

			var execute_activation_after_discard = func(chosen_tgt: Variant):
				var cost_l := cost_raw.to_lower()
				if not ("sacrifice" in cost_l):
					finalize_with_sac.call(chosen_tgt, null)
					return
				var self_full := str(card_node.card_data.get("name", "")).to_lower().split(" // ")[0].strip_edges()
				var self_short := self_full.split(",")[0].strip_edges() if "," in self_full else self_full
				var is_self_sac := ("sacrifice ~" in cost_l or "sacrifice this" in cost_l or (not self_full.is_empty() and ("sacrifice " + self_full) in cost_l) or (self_short.length() >= 3 and ("sacrifice " + self_short) in cost_l))
				if is_self_sac:
					finalize_with_sac.call(chosen_tgt, card_node)
					return
				var sac_cands: Array[Node3D] = []
				for p in engine.battlefield_non_lands + engine.battlefield_lands:
					if not is_instance_valid(p) or not p.is_on_battlefield or engine.get_card_controller_id(p) != engine.local_player_id: continue
					if "another" in cost_l and p == card_node: continue
					var p_tl := MagicRules.get_card_type_line(p.card_data).to_lower()
					if "creature" in cost_l and not MagicRules.is_creature(p.card_data): continue
					elif "artifact" in cost_l and not ("artifact" in p_tl): continue
					elif "enchantment" in cost_l and not ("enchantment" in p_tl): continue
					elif "land" in cost_l and not ("nonland" in cost_l) and not MagicRules.is_land(p.card_data): continue
					sac_cands.append(p)
				if sac_cands.is_empty():
					show_toast("No legal permanent to sacrifice!")
					return
				if sac_cands.size() == 1:
					finalize_with_sac.call(chosen_tgt, sac_cands[0])
					return
				var sac_opts: Array[String] = []
				for sc in sac_cands:
					var sl := str(sc.card_data.get("name", "Permanent"))
					if MagicRules.is_creature(sc.card_data):
						sl += " (%d/%d)" % [int(sc.dynamic_power), int(sc.dynamic_toughness)]
					sac_opts.append(sl)
				open_choice_popup("SACRIFICE COST — CHOOSE ONE", sac_opts, func(s_idx: int):
					if s_idx >= 0 and s_idx < sac_cands.size():
						finalize_with_sac.call(chosen_tgt, sac_cands[s_idx])
				)

			var execute_activation = func(chosen_tgt: Variant):
				var cost_l_d := cost_raw.to_lower()
				if "discard " in cost_l_d:
					var d_amt := AbilityResolver._extract_number(cost_l_d, "discard ")
					if engine.hand_cards.size() < d_amt:
						show_toast("Not enough cards in hand to discard!")
						return
					open_discard_choice(d_amt, func(did_disc: bool):
						if did_disc:
							execute_activation_after_discard.call(chosen_tgt)
					)
					return
				execute_activation_after_discard.call(chosen_tgt)

			var run_with_x := func(chosen_tgt):
				if "{X}" in cost_raw.to_upper():
					var max_x: int = engine.get_max_available_x(cost_raw, engine.local_player_id)
					open_x_stepper_popup(str(card_node.card_data.get("name", "Ability")), cost_raw, max_x, func(x_val: int):
						var x_cost := cost_raw.replace("{X}", "{%d}" % x_val).replace("{x}", "{%d}" % x_val)
						var x_eff := OracleParser.substitute_x_in_text(effect_raw, x_val)
						if engine.can_pay_and_drain_cost(x_cost, engine.local_player_id, {"is_activated": true}):
							if needs_tap: card_node.toggle_tap()
							var x_ab: Dictionary = ab.duplicate(); x_ab["effect_raw"] = x_eff
							engine._push_ability_to_stack(card_node, x_ab, "Activated (X=%d)" % x_val, chosen_tgt)
					)
				else:
					execute_activation.call(chosen_tgt)

			if not target_req.is_empty():
				start_generic_targeting("SELECT %s" % target_req.to_upper(), func(tgt): run_with_x.call(tgt), target_req, card_node)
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
				start_generic_targeting("RECONFIGURE — TARGET CREATURE", func(tgt):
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
			start_generic_targeting("FORTIFY — TARGET LAND", func(tgt):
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
			start_generic_targeting("STATION — TAP ANOTHER CREATURE", func(tgt):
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
			var door_oracle := str(door_face.get("oracle_text", ""))
			AbilityResolver.execute_effect_text(door_oracle, card_node, null, engine)
			engine.run_state_based_actions()
		)
		vbox.add_child(door_btn)





	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(140, 38)
	close_btn.pressed.connect(func(): popup.queue_free())
	vbox.add_child(close_btn)

	apply_custom_font(popup)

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
		if event is InputEventMouseButton and event.pressed: popup.queue_free()
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = engine.UI_BACKGROUND; style.border_color = engine.UI_BORDER; style.set_border_width_all(2)
	style.corner_radius_top_left = 10; style.corner_radius_top_right = 10; style.corner_radius_bottom_left = 10; style.corner_radius_bottom_right = 10
	style.content_margin_left = 20; style.content_margin_right = 20; style.content_margin_top = 16; style.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", style)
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

	apply_custom_font(popup)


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

func open_choice_popup(title_text: String, choice_labels: Array, on_chosen: Callable) -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var existing := engine.get_node_or_null("GenericChoiceUI")
	if existing: existing.queue_free()

	var popup := Control.new()
	popup.name = "GenericChoiceUI"
	popup.tree_exited.connect(func():
		if is_instance_valid(engine) and engine.has_method("resume_gameplay_after_decision"):
			engine.call_deferred("resume_gameplay_after_decision")
	)
	popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_to_group("dismissible_popup")
	engine.add_child(popup)

	var bg_overlay := ColorRect.new()
	bg_overlay.color = Color(0, 0, 0, 0.7)
	bg_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(bg_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = engine.UI_BACKGROUND; style.border_color = engine.UI_BORDER; style.set_border_width_all(2)
	style.corner_radius_top_left = 10; style.corner_radius_top_right = 10; style.corner_radius_bottom_left = 10; style.corner_radius_bottom_right = 10
	style.content_margin_left = 22; style.content_margin_right = 22; style.content_margin_top = 18; style.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	vbox.add_child(title)

	for i in range(choice_labels.size()):
		var idx := i
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(300, 42)
		btn.text = str(choice_labels[i])
		btn.pressed.connect(func():
			popup.queue_free()
			on_chosen.call(idx)
		)
		vbox.add_child(btn)

	var has_decline := choice_labels.size() >= 2 and "decline" in str(choice_labels[1]).to_lower()
	if not has_decline:
		var cancel_c_btn := Button.new()
		cancel_c_btn.text = "Cancel"
		cancel_c_btn.custom_minimum_size = Vector2(300, 36)
		cancel_c_btn.pressed.connect(func(): popup.queue_free())
		vbox.add_child(cancel_c_btn)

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
		if event is InputEventMouseButton and event.pressed: popup.queue_free()
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = engine.UI_BACKGROUND; style.border_color = engine.UI_BORDER; style.set_border_width_all(2)
	style.corner_radius_top_left = 10; style.corner_radius_top_right = 10; style.corner_radius_bottom_left = 10; style.corner_radius_bottom_right = 10
	style.content_margin_left = 22; style.content_margin_right = 22; style.content_margin_top = 18; style.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", style)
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
	popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	engine.add_child(popup)

	var bg_overlay := ColorRect.new()
	bg_overlay.color = Color(0, 0, 0, 0.65)
	bg_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(bg_overlay)

	bg_overlay.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed:
			var c_ref := instance_from_id(card_id) as Node3D if card_id != 0 else null
			if c_ref and is_instance_valid(c_ref) and c_ref.is_tapped: c_ref.toggle_tap()
			popup.queue_free()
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
			popup.queue_free()
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = engine.UI_BACKGROUND; style.border_color = engine.UI_BORDER; style.set_border_width_all(2)
	style.corner_radius_top_left = 10; style.corner_radius_top_right = 10; style.corner_radius_bottom_left = 10; style.corner_radius_bottom_right = 10
	style.content_margin_left = 20; style.content_margin_right = 20; style.content_margin_top = 16; style.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", style)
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

	for ab in abilities:
		var colors: Array = ab.get("colors", [])
		var fixed_combo: Array = ab.get("fixed_combo", [])
		var mana_cost: String = str(ab.get("mana_cost", ""))
		var life_cost: int = int(ab.get("life_cost", 0))
		var sac_cost: bool = bool(ab.get("sac_cost", false))
		var rest_text: String = str(ab.get("restriction_text", ""))
		var amt: int = int(ab.get("amount", 1))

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
				if c_ref and is_instance_valid(c_ref):
					engine.add_mana_from_ability(c_ref, ab_cap, "")
				popup.queue_free()
			)
			vbox.add_child(btn)
		else:
			if not note_str.is_empty():
				var note_lbl := Label.new()
				note_lbl.text = note_str.strip_edges()
				note_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				note_lbl.add_theme_font_size_override("font_size", 12)
				note_lbl.add_theme_color_override("font_color", Color(0.95, 0.78, 0.45, 1.0))
				vbox.add_child(note_lbl)
			var row := HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", 10)
			vbox.add_child(row)
			for col in colors:
				var c_str := str(col)
				var btn := Button.new()
				btn.custom_minimum_size = Vector2(52, 52)
				if engine.MANA_ICONS.has(c_str):
					var tex: Texture2D = load(engine.MANA_ICONS[c_str])
					if tex: btn.icon = tex; btn.expand_icon = true
				if btn.icon == null: btn.text = "{" + c_str + "}"
				var ab_cap := ab.duplicate(true)
				btn.pressed.connect(func():
					var c_ref := instance_from_id(card_id) as Node3D if card_id != 0 else null
					if c_ref and is_instance_valid(c_ref):
						engine.add_mana_from_ability(c_ref, ab_cap, c_str)
					popup.queue_free()
				)
				row.add_child(btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "Close"
	cancel_btn.custom_minimum_size = Vector2(140, 38)
	cancel_btn.pressed.connect(func(): popup.queue_free())
	vbox.add_child(cancel_btn)

	apply_custom_font(popup)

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
	var style := StyleBoxFlat.new()
	style.bg_color = engine.UI_BACKGROUND; style.border_color = engine.UI_BORDER; style.set_border_width_all(2)
	style.corner_radius_top_left = 10; style.corner_radius_top_right = 10; style.corner_radius_bottom_left = 10; style.corner_radius_bottom_right = 10
	style.content_margin_left = 20; style.content_margin_right = 20; style.content_margin_top = 16; style.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", style)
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
	panel.custom_minimum_size = Vector2(520, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = engine.UI_BACKGROUND
	style.border_color = engine.UI_BORDER
	style.set_border_width_all(2)
	style.corner_radius_top_left = 12; style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12; style.corner_radius_bottom_right = 12
	style.content_margin_left = 24; style.content_margin_right = 24
	style.content_margin_top = 20; style.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", style)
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

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = engine.UI_BACKGROUND; style.border_color = engine.UI_BORDER; style.set_border_width_all(2)
	style.corner_radius_top_left = 10; style.corner_radius_top_right = 10; style.corner_radius_bottom_left = 10; style.corner_radius_bottom_right = 10
	style.content_margin_left = 24; style.content_margin_right = 24; style.content_margin_top = 18; style.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", style)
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

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = engine.UI_BACKGROUND; style.border_color = engine.UI_BORDER; style.set_border_width_all(2)
	style.corner_radius_top_left = 10; style.corner_radius_top_right = 10; style.corner_radius_bottom_left = 10; style.corner_radius_bottom_right = 10
	style.content_margin_left = 22; style.content_margin_right = 22; style.content_margin_top = 18; style.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", style)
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
	if match_log_canvas and is_instance_valid(match_log_canvas):
		match_log_canvas.queue_free()
		match_log_canvas = null
		return
	match_log_canvas = CanvasLayer.new()
	match_log_canvas.name = "MatchLogUI"
	match_log_canvas.layer = 115
	engine.add_child(match_log_canvas)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.58)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.gui_input.connect(func(ev):
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
			toggle_match_log()
	)
	match_log_canvas.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	match_log_canvas.add_child(center)

	var vp_sz := engine.get_viewport().get_visible_rect().size
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(680.0, vp_sz.x - 28.0), minf(500.0, vp_sz.y - 36.0))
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
							lines.append("  [color=#66d4ff]▲ Cast / Trigger:[/color] %s" % str(d.get("card_name", "Ability")))
					GameEventLedger.EventType.STACK_RESOLVED:
						if cat in ["all", "spells"]:
							lines.append("  [color=#7ae582]✓ Resolved:[/color] %s" % str(d.get("card_name", "Ability")))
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
	apply_custom_font(match_log_canvas)
	close_b.grab_focus()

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
	var style := StyleBoxFlat.new()
	style.bg_color = engine.UI_BACKGROUND; style.border_color = engine.UI_BORDER; style.set_border_width_all(2)
	style.corner_radius_top_left = 10; style.corner_radius_top_right = 10; style.corner_radius_bottom_left = 10; style.corner_radius_bottom_right = 10
	style.content_margin_left = 22; style.content_margin_right = 22; style.content_margin_top = 18; style.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", style)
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
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if is_instance_valid(ac): ac.queue_free()
	)
	ac.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ac.add_child(center)

	var vp_sz := engine.get_viewport().get_visible_rect().size
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(420.0, vp_sz.x - 24.0), 270.0)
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

	var done_btn := Button.new()
	done_btn.text = "Close"
	done_btn.custom_minimum_size = Vector2(0, 38)
	done_btn.pressed.connect(func():
		if is_instance_valid(ac): ac.queue_free()
	)
	vbox.add_child(done_btn)
	apply_custom_font(ac)

func toggle_settings_menu() -> void:
	if settings_canvas and is_instance_valid(settings_canvas):
		settings_canvas.queue_free()
		settings_canvas = null
		return

	settings_canvas = CanvasLayer.new()
	settings_canvas.name = "SettingsMenuUI"
	settings_canvas.layer = 115
	engine.add_child(settings_canvas)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	settings_canvas.add_child(bg)
	bg.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed: toggle_settings_menu()
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	settings_canvas.add_child(center)

	var panel := PanelContainer.new()
	var vp_sz := engine.get_viewport().get_visible_rect().size
	panel.custom_minimum_size = Vector2(minf(600.0, vp_sz.x - 24.0), 0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "GAME SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	vbox.add_child(title)
	vbox.add_child(HSeparator.new())

	var jit_btn := Button.new()
	var _jit_lbl := func() -> String:
		var on_v: bool = bool(engine.organic_card_jitter) if "organic_card_jitter" in engine else true
		return "Natural Card Placement: ON" if on_v else "Natural Card Placement: OFF"
	jit_btn.text = _jit_lbl.call()
	jit_btn.custom_minimum_size = Vector2(0, 38)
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
	jit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jit_btn.custom_minimum_size = Vector2(0, 38)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	vbox.add_child(grid)
	grid.add_child(jit_btn)

	var audio_btn := Button.new()
	audio_btn.text = "🔊 Audio & Volume..."
	audio_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	audio_btn.custom_minimum_size = Vector2(0, 38)
	audio_btn.pressed.connect(func(): open_audio_settings_dialog())
	grid.add_child(audio_btn)

	var surface_btn := Button.new()
	var _sf_label := func() -> String:
		var t_id: String = str(engine.current_playmat_theme) if "current_playmat_theme" in engine else "classic_felt"
		return "Surface: " + t_id.replace("_", " ").capitalize()
	surface_btn.text = _sf_label.call()
	surface_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	surface_btn.custom_minimum_size = Vector2(0, 38)
	surface_btn.pressed.connect(func():
		var themes: Array = Array(engine.TABLE_SURFACES)
		var cur_idx: int = themes.find(str(engine.current_playmat_theme))
		var next_t: String = themes[(cur_idx + 1) % themes.size()]
		engine.apply_playmat_theme(next_t)
		surface_btn.text = _sf_label.call()
	)
	grid.add_child(surface_btn)

	if engine.is_network_multiplayer():
		var resync_btn := Button.new()
		resync_btn.text = "Resync Board (MP)"
		resync_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		resync_btn.custom_minimum_size = Vector2(0, 38)
		resync_btn.pressed.connect(func():
			toggle_settings_menu()
			if (engine.network_manager != null and engine.network_manager.is_hosting):
				engine.sync_network_state()
			else:
				engine.network_manager.dispatch_game_action("REQUEST_RESYNC", {})
			show_toast("Board resync requested", Color(0.55, 0.85, 1.0, 1.0))
		)
		grid.add_child(resync_btn)


	var touch_btn := Button.new()
	touch_btn.text = "Touch Action Bar: ON" if touch_controls_enabled else "Touch Action Bar: OFF"
	touch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	touch_btn.custom_minimum_size = Vector2(0, 42)
	touch_btn.pressed.connect(func():
		touch_controls_enabled = not touch_controls_enabled
		touch_btn.text = "Touch Action Bar: ON" if touch_controls_enabled else "Touch Action Bar: OFF"
		setup_touch_action_bar()
	)
	grid.add_child(touch_btn)

	var undo_btn := Button.new()
	undo_btn.text = "↩ Undo Last Action"
	undo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	undo_btn.custom_minimum_size = Vector2(0, 40)
	undo_btn.disabled = engine.is_network_multiplayer() or engine.undo_stack.is_empty()
	undo_btn.pressed.connect(func():
		toggle_settings_menu()
		if engine.has_method("undo_last_action"): engine.undo_last_action()
	)
	grid.add_child(undo_btn)

	var save_btn := Button.new()
	save_btn.text = "💾 Save Game"
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.custom_minimum_size = Vector2(0, 40)
	save_btn.pressed.connect(func():
		if engine.has_method("save_game_to_disk") and engine.save_game_to_disk():
			save_btn.text = "💾 Saved!"
	)
	grid.add_child(save_btn)

	var load_g_btn := Button.new()
	load_g_btn.text = "📂 Load Saved Game"
	load_g_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_g_btn.custom_minimum_size = Vector2(0, 40)
	load_g_btn.disabled = not FileAccess.file_exists("user://savegame.json")
	load_g_btn.pressed.connect(func():
		toggle_settings_menu()
		if engine.has_method("load_game_from_disk"): engine.load_game_from_disk()
	)
	grid.add_child(load_g_btn)

	var spd_btn := Button.new()
	var _spd_label := func() -> String:
		if engine.controller_cursor_speed < 750.0: return "Controller Cursor Speed: Slow"
		elif engine.controller_cursor_speed > 1150.0: return "Controller Cursor Speed: Fast"
		return "Controller Cursor Speed: Normal"
	spd_btn.text = _spd_label.call()
	spd_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spd_btn.custom_minimum_size = Vector2(0, 38)
	spd_btn.pressed.connect(func():
		if engine.controller_cursor_speed < 750.0: engine.controller_cursor_speed = 950.0
		elif engine.controller_cursor_speed < 1150.0: engine.controller_cursor_speed = 1350.0
		else: engine.controller_cursor_speed = 650.0
		spd_btn.text = _spd_label.call()
	)
	grid.add_child(spd_btn)

	var log_btn := Button.new()
	log_btn.text = "Match Event Log"
	log_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_btn.custom_minimum_size = Vector2(0, 38)
	log_btn.pressed.connect(func():
		toggle_settings_menu()
		toggle_match_log()
	)
	grid.add_child(log_btn)

	var ctrl_btn := Button.new()
	ctrl_btn.text = "Xbox Controller Guide"
	ctrl_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl_btn.custom_minimum_size = Vector2(0, 38)
	ctrl_btn.pressed.connect(func():
		toggle_settings_menu()
		toggle_controller_help()
	)
	grid.add_child(ctrl_btn)

	var reset_btn := Button.new()
	reset_btn.text = "New Game / Reselect Decks"
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.custom_minimum_size = Vector2(0, 38)
	reset_btn.pressed.connect(func():
		toggle_settings_menu()
		engine.reset_game_and_reselect_decks()
	)
	grid.add_child(reset_btn)

	var quit_btn := Button.new()
	quit_btn.text = "Quit Game"
	quit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quit_btn.custom_minimum_size = Vector2(0, 38)
	quit_btn.pressed.connect(func():
		if is_instance_valid(engine) and engine.get_tree():
			engine.get_tree().quit()
	)
	grid.add_child(quit_btn)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(0, 36)
	close_btn.pressed.connect(func(): toggle_settings_menu())
	vbox.add_child(close_btn)

	apply_custom_font(settings_canvas)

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
	panel.custom_minimum_size = Vector2(560, 0)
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

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(420, 0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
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
	if tracker_canvas and is_instance_valid(tracker_canvas):
		tracker_canvas.queue_free()
		tracker_canvas = null
		return

	tracker_canvas = CanvasLayer.new()
	tracker_canvas.name = "TableTrackersUI"
	tracker_canvas.layer = 115
	engine.add_child(tracker_canvas)

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.75)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	tracker_canvas.add_child(bg)
	bg.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed: toggle_table_trackers()
	)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	tracker_canvas.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(680, 520)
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

	apply_custom_font(tracker_canvas)


var _turn_banner_canvas: CanvasLayer = null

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
	var style := StyleBoxFlat.new()
	var is_local: bool = (pid == engine.local_player_id)
	style.bg_color = Color(0.08, 0.11, 0.14, 0.92)
	style.border_color = Color(0.40, 0.92, 0.50, 0.95) if is_local else Color(0.95, 0.78, 0.32, 0.95)
	style.set_border_width_all(2)
	style.corner_radius_top_left = 10; style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10; style.corner_radius_bottom_right = 10
	style.content_margin_left = 26; style.content_margin_right = 26
	style.content_margin_top = 8; style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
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


func open_multiplayer_lobby() -> void:
	if lobby_canvas and is_instance_valid(lobby_canvas):
		lobby_canvas.queue_free()
		lobby_canvas = null
		return

	lobby_canvas = CanvasLayer.new()
	lobby_canvas.name = "MultiplayerLobbyUI"
	lobby_canvas.layer = 125
	engine.add_child(lobby_canvas)

	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.06, 0.80)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	lobby_canvas.add_child(bg)

	var vp_sz := engine.get_viewport().get_visible_rect().size
	var is_compact := vp_sz.x < 820.0 or vp_sz.y < 520.0

	var pill_btn := StyleBoxFlat.new()
	pill_btn.bg_color = Color(0.13, 0.17, 0.26, 0.96); pill_btn.border_color = Color(0.45, 0.58, 0.78, 0.85); pill_btn.set_border_width_all(1)
	pill_btn.set_corner_radius_all(12); pill_btn.content_margin_left = 12; pill_btn.content_margin_right = 12
	var hover_btn := pill_btn.duplicate() as StyleBoxFlat
	hover_btn.bg_color = Color(0.20, 0.26, 0.38, 1.0); hover_btn.border_color = Color(0.95, 0.80, 0.42, 1.0)
	var del_style := pill_btn.duplicate() as StyleBoxFlat
	del_style.bg_color = Color(0.38, 0.13, 0.14, 0.96); del_style.border_color = Color(0.88, 0.35, 0.35, 0.95)
	var start_style := pill_btn.duplicate() as StyleBoxFlat
	start_style.bg_color = Color(0.14, 0.38, 0.22, 0.98); start_style.border_color = Color(0.42, 0.85, 0.52, 1.0); start_style.set_border_width_all(2)
	var showcase_style := StyleBoxFlat.new()
	showcase_style.bg_color = Color(0.05, 0.07, 0.12, 0.94); showcase_style.border_color = Color(0.86, 0.72, 0.34, 0.92)
	showcase_style.set_border_width_all(2); showcase_style.set_corner_radius_all(10); showcase_style.set_content_margin_all(8)
	var showcase_hover := showcase_style.duplicate() as StyleBoxFlat
	showcase_hover.border_color = Color(0.98, 0.85, 0.45, 1.0)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	lobby_canvas.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(840.0, vp_sz.x - 16.0), minf(600.0, vp_sz.y - 16.0))
	var p_style := StyleBoxFlat.new()
	p_style.bg_color = Color(0.06, 0.07, 0.11, 0.96); p_style.border_color = Color(0.90, 0.75, 0.38, 0.92); p_style.set_border_width_all(2)
	p_style.set_corner_radius_all(18)
	p_style.content_margin_left = 14 if is_compact else 24; p_style.content_margin_right = 14 if is_compact else 24
	p_style.content_margin_top = 12 if is_compact else 18; p_style.content_margin_bottom = 12 if is_compact else 18
	panel.add_theme_stylebox_override("panel", p_style)
	center.add_child(panel)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 10)
	panel.add_child(outer_vbox)

	# Header matching Single Player Setup
	var hdr_hbox := HBoxContainer.new()
	hdr_hbox.add_theme_constant_override("separation", 10)
	outer_vbox.add_child(hdr_hbox)

	var back_btn := Button.new()
	back_btn.text = "← Main Menu"
	back_btn.custom_minimum_size = Vector2(124, 38)
	back_btn.add_theme_stylebox_override("normal", pill_btn)
	back_btn.add_theme_stylebox_override("hover", hover_btn)
	back_btn.pressed.connect(func(): open_multiplayer_lobby())
	hdr_hbox.add_child(back_btn)

	var title := Label.new()
	title.text = "MULTIPLAYER SETUP"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.50, 1.0))
	hdr_hbox.add_child(title)

	var hdr_sp := Control.new()
	hdr_sp.custom_minimum_size = Vector2(124, 38)
	hdr_hbox.add_child(hdr_sp)

	outer_vbox.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer_vbox.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(vbox)

	var nm: NetworkManager = engine.network_manager
	var status_lbl := Label.new()
	status_lbl.text = "Status: %s" % ("Host / Connected" if (nm and nm.is_network_active()) else "Offline (Host or Join a Room)")
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_lbl.add_theme_font_size_override("font_size", 13)
	status_lbl.add_theme_color_override("font_color", Color(0.65, 0.9, 1.0, 1.0))
	vbox.add_child(status_lbl)

	var seats_lbl := Label.new()
	seats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seats_lbl.add_theme_font_size_override("font_size", 12)
	vbox.add_child(seats_lbl)

	var refresh_seats := func():
		if not is_instance_valid(seats_lbl) or not nm: return
		var parts: Array[String] = []
		for s in [1, 2, 3, 4]:
			var d_ready: String = (" — Deck: " + str(nm.seat_decks[s].get("deckName", "Ready"))) if nm.seat_decks.has(s) else " — (Selecting Deck...)"
			if nm.seat_to_peer.has(s):
				parts.append("Seat %d: %s%s" % [s, str(nm.seat_names.get(s, "Human")), d_ready])
			else:
				parts.append("Seat %d: AI Bot (Random Deck)" % s)
		seats_lbl.text = "\n".join(parts)
	refresh_seats.call()

	if nm:
		var status_cb := func(txt: String, _ok: bool):
			if is_instance_valid(status_lbl): status_lbl.text = "Status: " + txt
		nm.lobby_updated.connect(refresh_seats)
		nm.connection_status_changed.connect(status_cb)
		lobby_canvas.tree_exited.connect(func():
			if is_instance_valid(nm):
				if nm.lobby_updated.is_connected(refresh_seats): nm.lobby_updated.disconnect(refresh_seats)
				if nm.connection_status_changed.is_connected(status_cb): nm.connection_status_changed.disconnect(status_cb)
		)

	var room_row := HBoxContainer.new()
	room_row.add_theme_constant_override("separation", 6)
	vbox.add_child(room_row)

	var host_room_btn := Button.new()
	host_room_btn.text = "Host Room"
	host_room_btn.custom_minimum_size = Vector2(108, 38)
	host_room_btn.add_theme_stylebox_override("normal", start_style)
	host_room_btn.add_theme_stylebox_override("hover", hover_btn)
	room_row.add_child(host_room_btn)

	var copy_code_btn := Button.new()
	copy_code_btn.text = ("Copy: " + nm.current_room_code) if (nm and not nm.current_room_code.is_empty()) else "Copy Code"
	copy_code_btn.custom_minimum_size = Vector2(106, 38)
	copy_code_btn.add_theme_stylebox_override("normal", pill_btn)
	copy_code_btn.add_theme_stylebox_override("hover", hover_btn)
	room_row.add_child(copy_code_btn)

	var code_in := LineEdit.new()
	code_in.placeholder_text = "Room Code"
	code_in.max_length = 12
	code_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_in.custom_minimum_size = Vector2(90, 38)
	room_row.add_child(code_in)

	var join_room_btn := Button.new()
	join_room_btn.text = "Join Room"
	join_room_btn.custom_minimum_size = Vector2(102, 38)
	join_room_btn.add_theme_stylebox_override("normal", pill_btn)
	join_room_btn.add_theme_stylebox_override("hover", hover_btn)
	room_row.add_child(join_room_btn)

	host_room_btn.pressed.connect(func():
		if nm:
			var err := nm.host_room()
			if err == OK:
				copy_code_btn.text = "Copy: " + nm.current_room_code
				DisplayServer.clipboard_set(nm.current_room_code)
				show_toast("Room %s created & copied!" % nm.current_room_code, Color(0.55, 0.92, 0.65, 1.0))
	)
	copy_code_btn.pressed.connect(func():
		if nm and not nm.current_room_code.is_empty():
			DisplayServer.clipboard_set(nm.current_room_code)
			show_toast("Copied Room Code: " + nm.current_room_code, Color(0.55, 0.92, 0.65, 1.0))
	)
	join_room_btn.pressed.connect(func():
		if nm: nm.join_room(code_in.text)
	)

	vbox.add_child(HSeparator.new())

	# Deck Row matching Single Player Setup
	var deck_row := HBoxContainer.new()
	deck_row.add_theme_constant_override("separation", 8)
	vbox.add_child(deck_row)
	var d_prev := Button.new(); d_prev.text = "◀"; d_prev.custom_minimum_size = Vector2(38, 40); deck_row.add_child(d_prev)
	var my_deck_opt := ScrollableSelectButton.new(self, "CHOOSE YOUR DECK")
	my_deck_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	my_deck_opt.custom_minimum_size = Vector2(0, 40)
	my_deck_opt.clip_text = true
	var cached_decks: Dictionary = engine.deck_loader._load_deck_cache() if engine.deck_loader else {}
	for dk in cached_decks.keys():
		my_deck_opt.add_item(str(cached_decks[dk].get("deckName", str(dk))))
		my_deck_opt.set_item_metadata(my_deck_opt.get_item_count() - 1, dk)
	deck_row.add_child(my_deck_opt)
	var d_next := Button.new(); d_next.text = "▶"; d_next.custom_minimum_size = Vector2(38, 40); deck_row.add_child(d_next)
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
			_auto_sync_mp.call()
	)
	d_next.pressed.connect(func():
		var cnt := my_deck_opt.get_item_count()
		if cnt > 0:
			my_deck_opt.select((my_deck_opt.selected + 1) % cnt)
			_auto_sync_mp.call()
	)
	my_deck_opt.item_selected.connect(func(_idx: int): _auto_sync_mp.call())
	if nm:
		var auto_conn_sync := func(_txt: String, is_ok: bool):
			if is_ok: _auto_sync_mp.call()
		nm.connection_status_changed.connect(auto_conn_sync)
		lobby_canvas.tree_exited.connect(func():
			if is_instance_valid(nm) and nm.connection_status_changed.is_connected(auto_conn_sync):
				nm.connection_status_changed.disconnect(auto_conn_sync)
		)

	# Large Showcase Thumbnails for Sleeve & Playmat
	var _make_mp_slv_thumb := func(path: String) -> Texture2D:
		if not path.is_empty() and FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img and not img.is_empty():
				img.resize(130, 180, Image.INTERPOLATE_LANCZOS)
				return ImageTexture.create_from_image(img)
		var def_tex: Texture2D = load("res://card_back.jpg") as Texture2D
		if def_tex != null:
			var def_img := def_tex.get_image()
			if def_img and not def_img.is_empty():
				var dup_img := def_img.duplicate() as Image
				dup_img.resize(130, 180, Image.INTERPOLATE_LANCZOS)
				return ImageTexture.create_from_image(dup_img)
		var fb := Image.create(130, 180, false, Image.FORMAT_RGBA8); fb.fill(Color(0.10, 0.17, 0.34, 1.0))
		return ImageTexture.create_from_image(fb)

	var _make_mp_mat_thumb := func(path: String) -> Texture2D:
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

	var my_seat_init: int = nm.get_local_seat_id() if nm else 1
	var cos_row := HBoxContainer.new()
	cos_row.add_theme_constant_override("separation", 14)
	cos_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(cos_row)

	# Sleeve Showcase
	var slv_panel := PanelContainer.new()
	slv_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slv_panel.add_theme_stylebox_override("panel", showcase_style)
	cos_row.add_child(slv_panel)
	var slv_vbox := VBoxContainer.new(); slv_vbox.add_theme_constant_override("separation", 5); slv_vbox.alignment = BoxContainer.ALIGNMENT_CENTER; slv_panel.add_child(slv_vbox)
	var slv_hdr := Label.new(); slv_hdr.text = "CARD SLEEVE"; slv_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slv_hdr.add_theme_font_size_override("font_size", 11); slv_hdr.add_theme_color_override("font_color", Color(0.95, 0.78, 0.35, 1.0)); slv_vbox.add_child(slv_hdr)
	var cur_slv_mp := str(engine.player_sleeves.get(my_seat_init, engine.player_sleeves.get(1, "")))
	var slv_cc := CenterContainer.new(); slv_vbox.add_child(slv_cc)
	var mp_slv_btn := Button.new(); mp_slv_btn.text = ""; mp_slv_btn.icon = _make_mp_slv_thumb.call(cur_slv_mp)
	mp_slv_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER; mp_slv_btn.expand_icon = true
	mp_slv_btn.custom_minimum_size = Vector2(58 if is_compact else 68, 80 if is_compact else 94)
	mp_slv_btn.add_theme_stylebox_override("normal", showcase_style); mp_slv_btn.add_theme_stylebox_override("hover", showcase_hover)
	slv_cc.add_child(mp_slv_btn)
	var slv_lbl := Label.new(); slv_lbl.text = cur_slv_mp.get_file() if not cur_slv_mp.is_empty() else "Default Card Back"; slv_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; slv_lbl.clip_text = true; slv_lbl.add_theme_font_size_override("font_size", 11); slv_vbox.add_child(slv_lbl)
	var mp_slv_opt := ScrollableSelectButton.new(self, "CHOOSE CARD SLEEVE"); mp_slv_opt.custom_minimum_size = Vector2(170, 28)
	mp_slv_opt.add_item("Preset: Default Card Back", 0); mp_slv_opt.set_item_metadata(0, "")
	var mp_b_slvs: Array = engine.get_builtin_cosmetics_list("sleeve") if engine.has_method("get_builtin_cosmetics_list") else []
	for bi in range(mp_b_slvs.size()):
		var b_i: Dictionary = mp_b_slvs[bi]
		mp_slv_opt.add_item("Preset: " + str(b_i["name"]), bi + 1); mp_slv_opt.set_item_metadata(bi + 1, str(b_i["path"]))
		if str(b_i["path"]) == cur_slv_mp: mp_slv_opt.selected = bi + 1
	slv_vbox.add_child(mp_slv_opt)
	var slv_b_row := HBoxContainer.new(); slv_b_row.alignment = BoxContainer.ALIGNMENT_CENTER; slv_b_row.add_theme_constant_override("separation", 6); slv_vbox.add_child(slv_b_row)
	var slv_pick := Button.new(); slv_pick.text = "Choose Art"; slv_pick.custom_minimum_size = Vector2(90, 32); slv_pick.add_theme_stylebox_override("normal", pill_btn); slv_pick.add_theme_stylebox_override("hover", hover_btn); slv_b_row.add_child(slv_pick)
	var slv_rst := Button.new(); slv_rst.text = "Reset"; slv_rst.custom_minimum_size = Vector2(58, 32); slv_rst.add_theme_stylebox_override("normal", del_style); slv_b_row.add_child(slv_rst)
	var _pick_mp_slv := func():
		if OS.get_name() == "Android": OS.request_permissions()
		var fd := FileDialog.new(); fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE; fd.access = FileDialog.ACCESS_FILESYSTEM; fd.use_native_dialog = true
		fd.title = "Select Your Custom Sleeve"; fd.add_filter("*.png, *.jpg, *.jpeg, *.webp", "Image Files"); lobby_canvas.add_child(fd)
		fd.file_selected.connect(func(path: String):
			var my_s: int = nm.get_local_seat_id() if nm else 1
			engine.set_player_sleeve(my_s, path)
			mp_slv_btn.icon = _make_mp_slv_thumb.call(path); slv_lbl.text = path.get_file(); _auto_sync_mp.call()
			fd.queue_free()
		)
		fd.canceled.connect(func(): fd.queue_free()); fd.popup_centered(Vector2i(700, 500))
	mp_slv_btn.pressed.connect(_pick_mp_slv); slv_pick.pressed.connect(_pick_mp_slv)
	mp_slv_opt.item_selected.connect(func(idx: int):
		var my_s: int = nm.get_local_seat_id() if nm else 1
		var p_path := str(mp_slv_opt.get_item_metadata(idx))
		engine.set_player_sleeve(my_s, p_path); mp_slv_btn.icon = _make_mp_slv_thumb.call(p_path); slv_lbl.text = mp_slv_opt.get_item_text(idx).replace("Preset: ", ""); _auto_sync_mp.call()
	)
	slv_rst.pressed.connect(func():
		var my_s: int = nm.get_local_seat_id() if nm else 1
		mp_slv_opt.selected = 0
		engine.set_player_sleeve(my_s, ""); mp_slv_btn.icon = _make_mp_slv_thumb.call(""); slv_lbl.text = "Default Card Back"; _auto_sync_mp.call()
	)

	# Playmat Showcase
	var mat_panel := PanelContainer.new()
	mat_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mat_panel.add_theme_stylebox_override("panel", showcase_style)
	cos_row.add_child(mat_panel)
	var mat_vbox := VBoxContainer.new(); mat_vbox.add_theme_constant_override("separation", 5); mat_vbox.alignment = BoxContainer.ALIGNMENT_CENTER; mat_panel.add_child(mat_vbox)
	var mat_hdr := Label.new(); mat_hdr.text = "PLAYMAT ART"; mat_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mat_hdr.add_theme_font_size_override("font_size", 11); mat_hdr.add_theme_color_override("font_color", Color(0.95, 0.78, 0.35, 1.0)); mat_vbox.add_child(mat_hdr)
	var cur_mat_mp := str(engine.player_playmats.get(my_seat_init, engine.player_playmats.get(1, "")))
	var mat_cc := CenterContainer.new(); mat_vbox.add_child(mat_cc)
	var mp_mat_btn := Button.new(); mp_mat_btn.text = ""; mp_mat_btn.icon = _make_mp_mat_thumb.call(cur_mat_mp)
	mp_mat_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER; mp_mat_btn.expand_icon = true
	mp_mat_btn.custom_minimum_size = Vector2(114 if is_compact else 136, 72 if is_compact else 84)
	mp_mat_btn.add_theme_stylebox_override("normal", showcase_style); mp_mat_btn.add_theme_stylebox_override("hover", showcase_hover)
	mat_cc.add_child(mp_mat_btn)
	var mat_lbl := Label.new(); mat_lbl.text = cur_mat_mp.get_file() if not cur_mat_mp.is_empty() else "Default Table Mat"; mat_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; mat_lbl.clip_text = true; mat_lbl.add_theme_font_size_override("font_size", 11); mat_vbox.add_child(mat_lbl)
	var mp_mat_opt := ScrollableSelectButton.new(self, "CHOOSE PLAYMAT"); mp_mat_opt.custom_minimum_size = Vector2(185, 28)
	mp_mat_opt.add_item("Preset: Default Table Mat", 0); mp_mat_opt.set_item_metadata(0, "")
	var mp_b_mats: Array = engine.get_builtin_cosmetics_list("playmat") if engine.has_method("get_builtin_cosmetics_list") else []
	for mi in range(mp_b_mats.size()):
		var m_i: Dictionary = mp_b_mats[mi]
		mp_mat_opt.add_item("Preset: " + str(m_i["name"]), mi + 1); mp_mat_opt.set_item_metadata(mi + 1, str(m_i["path"]))
		if str(m_i["path"]) == cur_mat_mp: mp_mat_opt.selected = mi + 1
	mat_vbox.add_child(mp_mat_opt)
	var mat_b_row := HBoxContainer.new(); mat_b_row.alignment = BoxContainer.ALIGNMENT_CENTER; mat_b_row.add_theme_constant_override("separation", 6); mat_vbox.add_child(mat_b_row)
	var mat_pick := Button.new(); mat_pick.text = "Choose Art"; mat_pick.custom_minimum_size = Vector2(90, 32); mat_pick.add_theme_stylebox_override("normal", pill_btn); mat_pick.add_theme_stylebox_override("hover", hover_btn); mat_b_row.add_child(mat_pick)
	var mat_rst := Button.new(); mat_rst.text = "Reset"; mat_rst.custom_minimum_size = Vector2(58, 32); mat_rst.add_theme_stylebox_override("normal", del_style); mat_b_row.add_child(mat_rst)
	var _pick_mp_mat := func():
		if OS.get_name() == "Android": OS.request_permissions()
		var fd := FileDialog.new(); fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE; fd.access = FileDialog.ACCESS_FILESYSTEM; fd.use_native_dialog = true
		fd.title = "Select Your Custom Playmat"; fd.add_filter("*.png, *.jpg, *.jpeg, *.webp", "Image Files"); lobby_canvas.add_child(fd)
		fd.file_selected.connect(func(path: String):
			var my_s: int = nm.get_local_seat_id() if nm else 1
			engine.set_player_playmat(my_s, path)
			mp_mat_btn.icon = _make_mp_mat_thumb.call(path); mat_lbl.text = path.get_file(); _auto_sync_mp.call()
			fd.queue_free()
		)
		fd.canceled.connect(func(): fd.queue_free()); fd.popup_centered(Vector2i(700, 500))
	mp_mat_btn.pressed.connect(_pick_mp_mat); mat_pick.pressed.connect(_pick_mp_mat)
	mp_mat_opt.item_selected.connect(func(idx: int):
		var my_s: int = nm.get_local_seat_id() if nm else 1
		var p_path := str(mp_mat_opt.get_item_metadata(idx))
		engine.set_player_playmat(my_s, p_path); mp_mat_btn.icon = _make_mp_mat_thumb.call(p_path); mat_lbl.text = mp_mat_opt.get_item_text(idx).replace("Preset: ", ""); _auto_sync_mp.call()
	)
	mat_rst.pressed.connect(func():
		var my_s: int = nm.get_local_seat_id() if nm else 1
		mp_mat_opt.selected = 0
		engine.set_player_playmat(my_s, ""); mp_mat_btn.icon = _make_mp_mat_thumb.call(""); mat_lbl.text = "Default Table Mat"; _auto_sync_mp.call()
	)

	var foot_row := HBoxContainer.new()
	foot_row.add_theme_constant_override("separation", 10)
	vbox.add_child(foot_row)

	var disc_btn := Button.new()
	disc_btn.text = "Disconnect"
	disc_btn.custom_minimum_size = Vector2(130, 44)
	disc_btn.add_theme_stylebox_override("normal", del_style)
	disc_btn.pressed.connect(func():
		if nm: nm.disconnect_game()
	)
	foot_row.add_child(disc_btn)

	var start_mp_btn := Button.new()
	start_mp_btn.text = "START MULTIPLAYER MATCH (HOST)"
	start_mp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_mp_btn.custom_minimum_size = Vector2(0, 44)
	start_mp_btn.add_theme_stylebox_override("normal", start_style)
	start_mp_btn.add_theme_stylebox_override("hover", start_style)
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
		nm.lobby_updated.connect(func():
			if is_instance_valid(start_mp_btn):
				start_mp_btn.disabled = not (nm.is_hosting and nm.is_network_active())
		)

	apply_custom_font(lobby_canvas)

func open_trigger_order_popup(trigs: Array, callback: Callable) -> void:
	var popup := CanvasLayer.new()
	popup.name = "TriggerOrderUI"
	popup.layer = 110
	engine.add_child(popup)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(400, 0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "ORDER SIMULTANEOUS TRIGGERS (1ST = RESOLVES LAST)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	vbox.add_child(title)

	var ordered := []
	var remaining := trigs.duplicate()

	var list_box := VBoxContainer.new()
	list_box.add_theme_constant_override("separation", 6)
	vbox.add_child(list_box)

	var rebuild := [Callable()]
	rebuild[0] = func():
		for ch in list_box.get_children(): ch.queue_free()
		for idx in range(remaining.size()):
			var item: Dictionary = remaining[idx]
			var p_name := str(item["perm"].card_data.get("name", "Card")) if is_instance_valid(item["perm"]) else "Card"
			var eff := str(item["trig"].get("effect_raw", "")).left(42)
			var b := Button.new()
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

func show_toast(msg: String, col: Color = Color(1.0, 0.55, 0.35, 1.0)) -> void:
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
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.12, 0.08, 0.08, 0.94); st.border_color = col; st.set_border_width_all(2)
	st.corner_radius_top_left = 10; st.corner_radius_top_right = 10; st.corner_radius_bottom_left = 10; st.corner_radius_bottom_right = 10
	st.content_margin_left = 18; st.content_margin_right = 18; st.content_margin_top = 8; st.content_margin_bottom = 8
	pan.add_theme_stylebox_override("panel", st)
	center.add_child(pan)
	var lbl := Label.new()
	lbl.text = msg
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.85, 1.0))
	pan.add_child(lbl)
	apply_custom_font(tc)
	var tw := engine.create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(pan, "modulate:a", 0.0, 0.4)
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
	var p_style := StyleBoxFlat.new()
	p_style.bg_color = Color(0.07, 0.09, 0.14, 0.98)
	p_style.border_color = Color(0.86, 0.72, 0.34, 0.92)
	p_style.set_border_width_all(2)
	p_style.set_corner_radius_all(12)
	p_style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", p_style)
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

func open_look_and_pick_popup(top_cards: Array, pick_count: int = 1, dest_zone: String = "hand", rest_zone: String = "bottom") -> void:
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
	panel.custom_minimum_size = Vector2(minf(780.0, vp_sz.x - 32.0), minf(420.0, vp_sz.y - 40.0))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "LOOK AT TOP %d — CHOOSE %d TO PUT INTO %s" % [top_cards.size(), pick_count, dest_zone.to_upper()]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	vbox.add_child(title)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 14)
	vbox.add_child(hbox)

	var chosen: Array = []
	var finalize_pick := func():
		if is_instance_valid(lc): lc.queue_free()
		for c_node in top_cards:
			if not is_instance_valid(c_node): continue
			if c_node in chosen:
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

	for c_node in top_cards:
		var c_vbox := VBoxContainer.new()
		c_vbox.add_theme_constant_override("separation", 8)
		hbox.add_child(c_vbox)

		var tex_rect := TextureRect.new()
		tex_rect.custom_minimum_size = Vector2(165, 230)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var card_tex: Texture2D = c_node.get_active_texture() if c_node.has_method("get_active_texture") else null
		if card_tex: tex_rect.texture = card_tex
		c_vbox.add_child(tex_rect)

		var pick_btn := Button.new()
		pick_btn.text = "Put in Hand"
		pick_btn.custom_minimum_size = Vector2(165, 38)
		pick_btn.pressed.connect(func():
			if c_node in chosen: return
			chosen.append(c_node)
			pick_btn.disabled = true
			pick_btn.text = "Selected"
			if chosen.size() >= pick_count:
				finalize_pick.call()
		)
		c_vbox.add_child(pick_btn)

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

func show_player_station_preview(pid: int) -> void:
	if not engine or not card_preview_canvas: return
	if player_preview_panel == null or not is_instance_valid(player_preview_panel):
		player_preview_panel = PanelContainer.new()
		player_preview_panel.name = "PlayerStationPreview"
		player_preview_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		player_preview_panel.anchor_left = 1.0; player_preview_panel.anchor_right = 1.0
		player_preview_panel.anchor_top = 0.5; player_preview_panel.anchor_bottom = 0.5
		player_preview_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		player_preview_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
		player_preview_panel.offset_left = -330; player_preview_panel.offset_right = -18
		player_preview_panel.offset_top = -170; player_preview_panel.offset_bottom = 170
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.08, 0.09, 0.13, 0.96); st.border_color = engine.UI_BORDER; st.set_border_width_all(2)
		st.corner_radius_top_left = 10; st.corner_radius_top_right = 10; st.corner_radius_bottom_left = 10; st.corner_radius_bottom_right = 10
		st.content_margin_left = 16; st.content_margin_right = 16; st.content_margin_top = 14; st.content_margin_bottom = 14
		player_preview_panel.add_theme_stylebox_override("panel", st)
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
	player_preview_panel.visible = true

func hide_player_station_preview() -> void:
	if player_preview_panel and is_instance_valid(player_preview_panel):
		player_preview_panel.visible = false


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
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.06, 0.10, 0.20, 0.94)
		style.border_color = Color(0.84, 0.72, 0.40, 0.92)
		style.set_border_width_all(2)
		style.set_corner_radius_all(14)
		style.content_margin_left = 20; style.content_margin_right = 20
		style.content_margin_top = 12; style.content_margin_bottom = 12
		panel.add_theme_stylebox_override("panel", style)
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
		var b_style := StyleBoxFlat.new()
		b_style.bg_color = Color(0.11, 0.20, 0.40, 1.0)
		b_style.border_color = Color(0.86, 0.72, 0.36, 0.95)
		b_style.set_border_width_all(2)
		b_style.set_corner_radius_all(10)
		act_btn.add_theme_stylebox_override("normal", b_style)
		act_btn.add_theme_stylebox_override("hover", b_style)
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
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.10, 0.20, 0.96)
	style.border_color = Color(0.95, 0.78, 0.35, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(16)
	style.content_margin_left = 26; style.content_margin_right = 26
	style.content_margin_top = 22; style.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", style)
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

	var roll_btn_style := StyleBoxFlat.new()
	roll_btn_style.bg_color = Color(0.11, 0.20, 0.42, 1.0)
	roll_btn_style.border_color = Color(0.95, 0.78, 0.35, 1.0)
	roll_btn_style.set_border_width_all(2)
	roll_btn_style.set_corner_radius_all(12)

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

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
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
		if ev is InputEventMouseButton and ev.pressed: canvas.queue_free()
	)
	canvas.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(center)

	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = engine.UI_BACKGROUND; st.border_color = engine.UI_BORDER; st.set_border_width_all(2)
	st.set_corner_radius_all(12); st.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", st)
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

	apply_custom_font(canvas)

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
		if ev is InputEventMouseButton and ev.pressed: canvas.queue_free()
	)
	canvas.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(center)

	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = engine.UI_BACKGROUND; st.border_color = engine.UI_BORDER; st.set_border_width_all(2)
	st.set_corner_radius_all(14); st.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", st)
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

	apply_custom_font(canvas)
