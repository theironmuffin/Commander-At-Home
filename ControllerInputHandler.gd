class_name ControllerInputHandler
extends RefCounted

var engine: Node = null

func setup(p_engine: Node) -> void:
	engine = p_engine

func _get_eb() -> Node:
	return engine.get_node_or_null("/root/EventBus") if (engine and engine.is_inside_tree()) else null

func is_modal_ui_open() -> bool:
	if engine.hud_manager:
		if engine.hud_manager.search_canvas and is_instance_valid(engine.hud_manager.search_canvas): return true
		if engine.hud_manager.settings_canvas and is_instance_valid(engine.hud_manager.settings_canvas): return true
		if engine.hud_manager.match_log_canvas and is_instance_valid(engine.hud_manager.match_log_canvas): return true
		if engine.hud_manager.controller_help_canvas and is_instance_valid(engine.hud_manager.controller_help_canvas): return true
		if engine.hud_manager.tracker_canvas and is_instance_valid(engine.hud_manager.tracker_canvas): return true
		if engine.hud_manager.token_canvas and is_instance_valid(engine.hud_manager.token_canvas): return true
		if engine.hud_manager.mulligan_canvas and is_instance_valid(engine.hud_manager.mulligan_canvas): return true
	for n_name in ["DeckSelectorUI", "ScrollablePickerUI", "ActivatedAbilitiesUI", "XStepperUI", "ModalChoiceUI", "ScrySurveilUI", "ManaPopupUI", "GenericChoiceUI", "FaceChoiceUI", "AudioSettingsUI", "TriggerOrderUI", "DungeonTrackerUI", "LookAndPickUI", "GameOverUI", "PlanechaseUI"]:
		var n := engine.get_node_or_null(n_name)
		if n and is_instance_valid(n): return true
	return false


func _find_visible_scroll_container(root: Node) -> ScrollContainer:
	if root is ScrollContainer and (root as ScrollContainer).is_visible_in_tree():
		return root as ScrollContainer
	for ch in root.get_children():
		var found := _find_visible_scroll_container(ch)
		if found != null: return found
	return null


func _setup_controller_cursor() -> void:
	engine._controller_cursor_canvas = CanvasLayer.new()
	engine._controller_cursor_canvas.name = "ControllerCursorHUD"
	engine._controller_cursor_canvas.layer = 200
	engine.add_child(engine._controller_cursor_canvas)

	engine._controller_cursor_node = Control.new()
	engine._controller_cursor_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	engine._controller_cursor_node.visible = false
	engine._controller_cursor_canvas.add_child(engine._controller_cursor_node)

	var outer := ColorRect.new()
	outer.color = Color(1.0, 0.85, 0.3, 0.95)
	outer.size = Vector2(18, 18)
	outer.position = Vector2(-9, -9)
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	engine._controller_cursor_node.add_child(outer)

	var inner := ColorRect.new()
	inner.color = Color(0.1, 0.12, 0.16, 1.0)
	inner.size = Vector2(10, 10)
	inner.position = Vector2(-5, -5)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	engine._controller_cursor_node.add_child(inner)

	var dot := ColorRect.new()
	dot.color = Color(1.0, 1.0, 1.0, 1.0)
	dot.size = Vector2(4, 4)
	dot.position = Vector2(-2, -2)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	engine._controller_cursor_node.add_child(dot)


func _get_controller_cursor_pos() -> Vector2:
	if engine._virtual_cursor_pos.x >= 0.0:
		return engine._virtual_cursor_pos
	return engine.get_viewport().get_mouse_position()


func _update_controller_cursor(delta: float) -> void:
	if Input.get_connected_joypads().is_empty():
		if engine._controller_cursor_node: engine._controller_cursor_node.visible = false
		return
	var vp := engine.get_viewport()
	var vp_size := vp.get_visible_rect().size
	if engine._virtual_cursor_pos.x < 0.0:
		engine._virtual_cursor_pos = vp_size * 0.5
	var is_mobile_os := OS.get_name() in ["Android", "iOS"]
	if engine._controller_cursor_node and is_mobile_os:
		engine._controller_cursor_node.visible = true
		engine._controller_cursor_node.position = engine._virtual_cursor_pos

	var lx: float = Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	var ly: float = Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	if engine._popup_nav_cooldown > 0.0:
		engine._popup_nav_cooldown -= delta
	var open_popup := _find_visible_popup_menu(engine.get_tree().root)
	if open_popup != null and open_popup.item_count > 0:
		if absf(ly) > 0.45 and engine._popup_nav_cooldown <= 0.0:
			var cur_idx: int = open_popup.get_focused_item()
			var step: int = 1 if ly > 0.0 else -1
			var next_idx: int = (cur_idx + step + open_popup.item_count) % open_popup.item_count if cur_idx >= 0 else 0
			open_popup.set_focused_item(next_idx)
			engine._popup_nav_cooldown = 0.18
		return
	var stick_vec := Vector2(lx, ly)
	if stick_vec.length() > 0.18:
		var prev_pos: Vector2 = engine._virtual_cursor_pos if is_mobile_os else vp.get_mouse_position()
		var next_pos: Vector2 = (prev_pos + stick_vec * engine.controller_cursor_speed * delta).clamp(Vector2.ZERO, vp_size)
		engine._virtual_cursor_pos = next_pos
		if engine._controller_cursor_node and is_mobile_os:
			engine._controller_cursor_node.position = next_pos
		var screen_pos: Vector2 = vp.get_screen_transform() * next_pos
		var prev_screen_pos: Vector2 = vp.get_screen_transform() * prev_pos
		vp.warp_mouse(screen_pos)
		if is_mobile_os:
			var mot := InputEventMouseMotion.new()
			mot.position = screen_pos
			mot.global_position = screen_pos
			mot.relative = screen_pos - prev_screen_pos
			Input.parse_input_event(mot)

		# Sync 3D card hover when cursor is over the 3D tabletop (not a UI panel)
		if vp.gui_get_hovered_control() == null:
			var hit_obj := _raycast_3d_at_screen_pos(next_pos)
			var hit_card := _find_card_node_from_collider(hit_obj)
			if hit_card != engine.hovered_card:
				if engine.hovered_card != null and is_instance_valid(engine.hovered_card):
					engine._on_card_unhovered(engine.hovered_card)
				if hit_card != null:
					engine._on_card_hovered(hit_card)

	if is_modal_ui_open():
		var ry: float = Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
		if absf(ry) > 0.18:
			var sc := _find_visible_scroll_container(engine)
			if sc != null:
				sc.scroll_vertical += int(ry * 750.0 * delta)


func _raycast_3d_at_screen_pos(screen_pos: Vector2) -> Object:
	var cam := engine.get_node_or_null("Camera3D") as Camera3D
	if not cam: return null
	var world := cam.get_world_3d()
	if not world: return null
	var origin := cam.project_ray_origin(screen_pos)
	var target := origin + cam.project_ray_normal(screen_pos) * 120.0
	var query := PhysicsRayQueryParameters3D.create(origin, target)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	var result := world.direct_space_state.intersect_ray(query)
	if result.is_empty(): return null
	return result.get("collider", null)


func _find_card_node_from_collider(obj: Object) -> Node3D:
	var cur: Node = obj as Node
	while cur != null:
		if cur.has_method("get_active_oracle_text"):
			return cur as Node3D
		cur = cur.get_parent()
	return null


func _synthesize_mouse_left_click() -> void:
	var pos: Vector2 = engine.get_viewport().get_screen_transform() * _get_controller_cursor_pos()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	Input.parse_input_event(down)
	engine.call_deferred("_synthesize_mouse_left_release", pos)


func _synthesize_mouse_left_release(pos: Vector2) -> void:
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.button_mask = 0
	up.pressed = false
	up.position = pos
	up.global_position = pos
	Input.parse_input_event(up)


func _find_visible_popup_menu(root: Node) -> PopupMenu:
	for ch in root.get_children():
		if ch is PopupMenu and (ch as PopupMenu).visible:
			return ch as PopupMenu
		var found := _find_visible_popup_menu(ch)
		if found != null:
			return found
	return null


func _activate_ui_control(ctrl: Control) -> bool:
	if ctrl == null or not is_instance_valid(ctrl): return false
	if ctrl is LineEdit:
		var le := ctrl as LineEdit
		if le.editable:
			le.grab_focus()
			le.caret_column = le.text.length()
			if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
				DisplayServer.virtual_keyboard_show(le.text)
			return true
	if ctrl is OptionButton:
		var ob := ctrl as OptionButton
		if not ob.disabled:
			ob.show_popup()
			return true
	if ctrl is CheckBox or ctrl is CheckButton:
		var cb := ctrl as BaseButton
		if not cb.disabled:
			cb.button_pressed = not cb.button_pressed
			cb.emit_signal("toggled", cb.button_pressed)
			cb.emit_signal("pressed")
			return true
	if ctrl is BaseButton:
		var bb := ctrl as BaseButton
		if not bb.disabled:
			bb.emit_signal("pressed")
			return true
	return false


func _handle_joypad_button(btn_idx: int) -> void:
	var vp := engine.get_viewport()
	match btn_idx:
		JOY_BUTTON_BACK:
			engine.hud_manager.toggle_controller_help()
			vp.set_input_as_handled()
		JOY_BUTTON_Y:
			if engine.hud_manager.phase_ui_label:
				engine.turn_manager.request_primary_action()
				vp.set_input_as_handled()
		JOY_BUTTON_START:
			engine.hud_manager.toggle_settings_menu()
			vp.set_input_as_handled()
		JOY_BUTTON_DPAD_UP:
			var open_popup := _find_visible_popup_menu(engine.get_tree().root)
			if open_popup != null and open_popup.item_count > 0:
				var cur_i: int = open_popup.get_focused_item()
				open_popup.set_focused_item((cur_i - 1 + open_popup.item_count) % open_popup.item_count if cur_i >= 0 else 0)
			else:
				var sc := _find_visible_scroll_container(engine)
				if sc: sc.scroll_vertical = maxi(0, sc.scroll_vertical - 120)
			vp.set_input_as_handled()
		JOY_BUTTON_DPAD_DOWN:
			var open_popup := _find_visible_popup_menu(engine.get_tree().root)
			if open_popup != null and open_popup.item_count > 0:
				var cur_i: int = open_popup.get_focused_item()
				open_popup.set_focused_item((cur_i + 1) % open_popup.item_count if cur_i >= 0 else 0)
			else:
				var sc := _find_visible_scroll_container(engine)
				if sc: sc.scroll_vertical += 120
			vp.set_input_as_handled()
		JOY_BUTTON_B:
			close_top_modal_or_cancel()
			vp.set_input_as_handled()
		JOY_BUTTON_DPAD_LEFT:
			if engine._controller_held_hand_card != null and is_instance_valid(engine._controller_held_hand_card) and (engine._controller_held_hand_card in engine.hand_cards):
				engine._controller_hand_reordered = true
				engine._reorder_hand_card(engine._controller_held_hand_card, -1)
				vp.set_input_as_handled()
				return
		JOY_BUTTON_DPAD_RIGHT:
			if engine._controller_held_hand_card != null and is_instance_valid(engine._controller_held_hand_card) and (engine._controller_held_hand_card in engine.hand_cards):
				engine._controller_hand_reordered = true
				engine._reorder_hand_card(engine._controller_held_hand_card, 1)
				vp.set_input_as_handled()
				return
		JOY_BUTTON_A:
			var open_popup := _find_visible_popup_menu(engine.get_tree().root)
			if open_popup != null:
				var p_idx: int = open_popup.get_focused_item()
				if p_idx < 0 and open_popup.item_count > 0:
					var mp: Vector2 = open_popup.get_mouse_position()
					var row_h: float = maxf(1.0, float(open_popup.size.y) / float(open_popup.item_count))
					p_idx = clampi(int(mp.y / row_h), 0, open_popup.item_count - 1)
				if p_idx >= 0 and p_idx < open_popup.item_count:
					var item_id: int = open_popup.get_item_id(p_idx)
					open_popup.index_pressed.emit(p_idx)
					open_popup.id_pressed.emit(item_id)
					open_popup.hide()
				vp.set_input_as_handled()
				return
			var hovered_ctrl := vp.gui_get_hovered_control()
			if _activate_ui_control(hovered_ctrl):
				vp.set_input_as_handled()
				return
			if hovered_ctrl != null:
				_synthesize_mouse_left_click()
				vp.set_input_as_handled()
				return
			var hit_obj := _raycast_3d_at_screen_pos(_get_controller_cursor_pos())
			var target_card: Node3D = engine.hovered_card if (engine.hovered_card != null and is_instance_valid(engine.hovered_card)) else _find_card_node_from_collider(hit_obj)
			if target_card != null and is_instance_valid(target_card):
				if target_card.is_on_battlefield:
					engine._on_card_clicked_on_battlefield(target_card, MOUSE_BUTTON_LEFT)
				elif target_card in engine.hand_cards:
					engine._controller_held_hand_card = target_card
					engine._controller_hand_reordered = false
				else:
					engine._on_card_played(target_card)
			elif hit_obj is Node and (hit_obj as Node).has_meta("zone_kind"):
				var zn := hit_obj as Node
				var pid: int = int(zn.get_meta("zone_pid"))
				var zkind: String = str(zn.get_meta("zone_kind"))
				if zkind == "graveyard":
					var cards: Array = engine.graveyard_stack if pid == engine.local_player_id else engine.player_graveyards.get(pid, [])
					engine.hud_manager.open_zone_viewer("%s's Graveyard" % engine.get_player_display_name(pid), cards, pid)
				else:
					var cards: Array = engine.exile_stack if pid == engine.local_player_id else engine.player_exile.get(pid, [])
					engine.hud_manager.open_zone_viewer("%s's Exile" % engine.get_player_display_name(pid), cards, pid)
			else:
				_synthesize_mouse_left_click()
			vp.set_input_as_handled()
		JOY_BUTTON_X:
			var target_card: Node3D = engine.hovered_card if (engine.hovered_card != null and is_instance_valid(engine.hovered_card)) else _find_card_node_from_collider(_raycast_3d_at_screen_pos(_get_controller_cursor_pos()))
			if target_card != null and is_instance_valid(target_card) and target_card.is_on_battlefield:
				if engine.turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS and engine.turn_manager.is_local_player_turn() and engine.get_card_owner_id(target_card) == engine.local_player_id:
					engine.combat_manager.handle_declare_attacker_key(target_card, false)
				else:
					engine.hud_manager.open_activated_abilities_menu(target_card)
				vp.set_input_as_handled()
		JOY_BUTTON_LEFT_SHOULDER:
			if engine.turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS and engine.turn_manager.is_local_player_turn():
				var target_card: Node3D = engine.hovered_card if (engine.hovered_card != null and is_instance_valid(engine.hovered_card)) else _find_card_node_from_collider(_raycast_3d_at_screen_pos(_get_controller_cursor_pos()))
				if target_card != null and is_instance_valid(target_card) and target_card.is_on_battlefield and engine.get_card_owner_id(target_card) == engine.local_player_id:
					engine.combat_manager.handle_declare_attacker_key(target_card, true)
				else:
					for c in engine.battlefield_non_lands:
						if is_instance_valid(c) and bool(c.get("is_attacking")) and engine.get_card_owner_id(c) == engine.local_player_id:
							engine.combat_manager.handle_declare_attacker_key(c, true)
			elif engine.hud_manager.search_canvas and engine.hud_manager.search_canvas.is_inside_tree():
				engine.hud_manager.search_canvas.queue_free(); engine.hud_manager.search_canvas = null
			else:
				engine.hud_manager.open_zone_viewer("%s's Graveyard" % engine.get_player_display_name(engine.local_player_id), engine.graveyard_stack, engine.local_player_id)
			vp.set_input_as_handled()
		JOY_BUTTON_RIGHT_SHOULDER:
			if engine.turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS and engine.turn_manager.is_local_player_turn():
				engine.combat_manager.cycle_next_attacker()
			elif engine.hud_manager.search_canvas and engine.hud_manager.search_canvas.is_inside_tree():
				engine.hud_manager.search_canvas.queue_free(); engine.hud_manager.search_canvas = null
			else:
				engine.hud_manager.open_zone_viewer("%s's Exile" % engine.get_player_display_name(engine.local_player_id), engine.exile_stack, engine.local_player_id)
			vp.set_input_as_handled()
		JOY_BUTTON_LEFT_STICK:
			if engine.turn_manager.is_local_player_turn():
				if engine.hovered_card and engine.hovered_card.is_on_battlefield:
					engine.zone_manager.untap_single_card(engine.hovered_card)
				else:
					engine.zone_manager.untap_all(engine.local_player_id)
				vp.set_input_as_handled()



func close_top_modal_or_cancel() -> bool:
	var focus_ctrl := engine.get_viewport().gui_get_focus_owner()
	if focus_ctrl is LineEdit or focus_ctrl is TextEdit:
		focus_ctrl.release_focus()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_hide()
		return true
	var open_popup := _find_visible_popup_menu(engine.get_tree().root)
	if open_popup != null:
		open_popup.hide()
		return true
	for sub_n in ["KeybindsUI", "AudioSettingsUI"]:
		var sn := engine.get_node_or_null(sub_n)
		if sn and is_instance_valid(sn) and not sn.is_queued_for_deletion():
			sn.queue_free()
			return true
	var dismissibles := engine.get_tree().get_nodes_in_group("dismissible_popup")
	if not dismissibles.is_empty():
		var top_p: Node = dismissibles[dismissibles.size() - 1]
		if is_instance_valid(top_p) and not top_p.is_queued_for_deletion():
			if top_p.name in ["XStepperUI", "ModalChoiceUI", "FaceChoiceUI", "GenericChoiceUI"]:
				engine.set_meta("_last_cancel_was_action", true)
			top_p.queue_free()
			return true
	var mana_pop := engine.get_node_or_null("ManaPopupUI")
	if mana_pop and is_instance_valid(mana_pop) and not mana_pop.is_queued_for_deletion():
		if mana_pop.has_meta("cancel_untap_card_id"):
			var c_id_m: int = int(mana_pop.get_meta("cancel_untap_card_id"))
			var c_ref_m := instance_from_id(c_id_m) as Node3D if c_id_m != 0 else null
			if c_ref_m and is_instance_valid(c_ref_m) and c_ref_m.is_tapped:
				c_ref_m.toggle_tap()
		engine.set_meta("_last_cancel_was_action", true)
		mana_pop.queue_free()
		return true
	for ui_n in ["ActivatedAbilitiesUI", "StackInspectorUI", "CardZoomUI", "ZoneViewerUI", "GraveyardViewerUI", "CommanderDamageUI", "PlanechaseUI", "DungeonTrackerUI"]:
		var un := engine.get_node_or_null(ui_n)
		if un and is_instance_valid(un) and not un.is_queued_for_deletion():
			if ui_n == "ActivatedAbilitiesUI":
				engine.set_meta("_last_cancel_was_action", true)
			un.queue_free()
			return true
	if engine.hud_manager.settings_canvas and is_instance_valid(engine.hud_manager.settings_canvas):
		engine.hud_manager.toggle_settings_menu()
		return true
	if engine.hud_manager.tracker_canvas and is_instance_valid(engine.hud_manager.tracker_canvas):
		engine.hud_manager.toggle_table_trackers()
		return true
	if engine.hud_manager.match_log_canvas and is_instance_valid(engine.hud_manager.match_log_canvas):
		engine.hud_manager.toggle_match_log()
		return true
	if engine.hud_manager.controller_help_canvas and is_instance_valid(engine.hud_manager.controller_help_canvas):
		engine.hud_manager.toggle_controller_help()
		return true
	if engine.hud_manager.search_canvas and engine.hud_manager.search_canvas.is_inside_tree():
		engine.hud_manager.search_canvas.queue_free(); engine.hud_manager.search_canvas = null
		return true
	if engine.hud_manager.targeting_attachment != null or engine.hud_manager.active_target_callback.is_valid():
		engine.set_meta("_last_cancel_was_action", true)
		engine.hud_manager.cancel_attachment_targeting()
		return true
	if engine.combat_manager.selected_blocker != null:
		if is_instance_valid(engine.combat_manager.selected_blocker) and engine.combat_manager.selected_blocker.has_method("set_highlight"):
			engine.combat_manager.selected_blocker.set_highlight(false)
		engine.combat_manager.selected_blocker = null
		return true
	return false



