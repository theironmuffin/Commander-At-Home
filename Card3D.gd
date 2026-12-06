extends Area3D

signal card_played(card_node: Node3D)
signal card_reordered(card_node: Node3D, dir: int)
signal card_hovered(card_node: Node3D)
signal card_unhovered(card_node: Node3D)
signal card_clicked_on_battlefield(card_node: Node3D, button_index: int)
signal card_texture_ready(texture: Texture2D)

const CARD_SHADER = preload("res://card_shader.gdshader")
const LOCAL_CARD_BACK = preload("res://card_back.jpg")
const BELEREN_FONT = preload("res://Beleren.ttf")

@export var card_data: Dictionary = {}

@onready var front_face: MeshInstance3D = $FrontFace
@onready var front_http_request: HTTPRequest = $FrontHTTPRequest
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var net_uid: int = 0
var is_hovered: bool = false
var is_interactive: bool = true
var is_on_battlefield: bool = false
var is_tapped: bool = false
var is_token: bool = false
var in_library: bool = false
var is_highlighted: bool = false
var is_playable_glow: bool = false

var front_face_rest_pos: Vector3
var stored_front_texture: Texture2D = null
var stored_back_texture: Texture2D = null
var custom_sleeve_texture: Texture2D = null

# Multi-Face / Split / Adventure / Room State
var active_face_index: int = 0
var is_on_adventure: bool = false
var is_fused_cast: bool = false
var unlocked_rooms: Array[int] = []

var attached_to: Node3D = null
var attachments: Array[Node3D] = []

var counter_amount: int = 0
var plus_counters: int = 0
var custom_counters: Dictionary = {}
var marked_damage: int = 0
var has_deathtouch_damage: bool = false
var dynamic_power: int = 0
var dynamic_toughness: int = 0
var is_attacking: bool = false
var is_blocking: bool = false
var attacking_target_player_id: int = 0
var blocking_target_creature: Node3D = null

var has_summoning_sickness: bool = true
var loyalty_activated_this_turn: bool = false
var class_level: int = 1
var goaded_by_player_id: int = 0
var custom_statuses: Array[String] = []
var has_flying: bool = false
var parsed_abilities: Dictionary = {}

# Continuous Layer Modifications (Layer 6 & Layer 7)
var layer_granted_keywords: Array[String] = []
var layer_granted_activated_abilities: Array[Dictionary] = []
var layer_controller_id: int = -1
var type_overrides: Array[String] = []
var type_removals: Array[String] = []
var type_replace: String = ""
var color_overrides: Array[String] = []
var color_replace: Array[String] = []
var color_removals: Array[String] = []
var has_changeling: bool = false
var abilities_removed: bool = false
var layer_base_power_override: int = -999
var layer_base_toughness_override: int = -999
var layer_pt_switched: bool = false
var layer_power_modifier: int = 0
var layer_toughness_modifier: int = 0
var temp_power_modifier: int = 0
var temp_toughness_modifier: int = 0

var counter_label: Label3D
var token_label: Label3D
var pt_badge_label: Label3D
var loyalty_badge_label: Label3D
var combat_badge_label: Label3D
var status_badge_label: Label3D
var shader_mat: ShaderMaterial
var active_tween: Tween = null
var hover_tween: Tween = null
var damage_flash_mesh: MeshInstance3D = null
var damage_flash_mat: StandardMaterial3D = null
var damage_flash_tween: Tween = null
var damage_shake_tween: Tween = null
var _fly_phase: float = 0.0
var _flair_root: Node3D = null
var _flair_items: Array[Dictionary] = []
var _flair_signature: String = ""
var _touch_active: bool = false
var _long_press_fired: bool = false
var _touch_index: int = -1
var _touch_down_pos: Vector2 = Vector2.ZERO
var _touch_down_time_ms: int = 0
var _mouse_drag_active: bool = false
var _mouse_down_pos: Vector2 = Vector2.ZERO
var _hand_reordered: bool = false
var _drag_start_world_pos: Vector3 = Vector3.ZERO
var _drag_start_screen_pos: Vector2 = Vector2.ZERO

func _ready() -> void:
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)

	front_face_rest_pos = front_face.position

	shader_mat = ShaderMaterial.new()
	shader_mat.shader = CARD_SHADER
	front_face.material_override = shader_mat

	var back_tex_to_use: Texture2D = custom_sleeve_texture if custom_sleeve_texture != null else LOCAL_CARD_BACK
	if back_tex_to_use:
		shader_mat.set_shader_parameter("back_tex", back_tex_to_use)

	if front_http_request:
		front_http_request.request_completed.connect(_on_front_request_completed)

	_setup_counter_label()
	_setup_pt_badge()
	_setup_combat_badge()
	_setup_status_badge()
	_setup_damage_flash()
	_setup_flair_root()
	_fly_phase = randf() * TAU
	reset_dynamic_stats()

	var event_bus = get_node_or_null("/root/EventBus")
	if event_bus:
		event_bus.phase_changed.connect(_on_phase_changed_trigger)

static var _bezier_badge_mat_billboard: ShaderMaterial = null
static var _bezier_badge_mat_flat: ShaderMaterial = null

static func _get_bezier_badge_mat(is_billboard: bool) -> ShaderMaterial:
	if is_billboard and _bezier_badge_mat_billboard != null:
		return _bezier_badge_mat_billboard
	if not is_billboard and _bezier_badge_mat_flat != null:
		return _bezier_badge_mat_flat
	var sh := Shader.new()
	if is_billboard:
		sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	float d = clamp(abs(UV.x - 0.5) * 2.0, 0.0, 1.0);
	float bez = 1.0 - (d * d * (3.0 - 2.0 * d));
	float v_f = smoothstep(0.0, 0.22, UV.y) * smoothstep(1.0, 0.78, UV.y);
	ALBEDO = vec3(0.04, 0.07, 0.14);
	ALPHA = pow(bez, 1.25) * v_f * 0.90;
}"""
	else:
		sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void fragment() {
	float d = clamp(abs(UV.x - 0.5) * 2.0, 0.0, 1.0);
	float bez = 1.0 - (d * d * (3.0 - 2.0 * d));
	float v_f = smoothstep(0.0, 0.22, UV.y) * smoothstep(1.0, 0.78, UV.y);
	ALBEDO = vec3(0.04, 0.07, 0.14);
	ALPHA = pow(bez, 1.25) * v_f * 0.90;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.render_priority = -1
	if is_billboard: _bezier_badge_mat_billboard = mat
	else: _bezier_badge_mat_flat = mat
	return mat

func _attach_bezier_backdrop(lbl: Label3D, quad_w: float, quad_h: float, is_billboard: bool) -> void:
	if lbl == null or lbl.get_node_or_null("BezierBackdrop") != null: return
	var mi := MeshInstance3D.new()
	mi.name = "BezierBackdrop"
	var qm := QuadMesh.new()
	qm.size = Vector2(quad_w, quad_h)
	mi.mesh = qm
	mi.material_override = _get_bezier_badge_mat(is_billboard)
	mi.position = Vector3(0.0, 0.0, -0.004)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lbl.add_child(mi)

func _sync_badge_backdrop(lbl: Label3D, base_w: float) -> void:
	if lbl == null: return
	var bd := lbl.get_node_or_null("BezierBackdrop") as MeshInstance3D
	if bd == null: return
	var has_t := lbl.visible and not lbl.text.strip_edges().is_empty()
	bd.visible = has_t
	if has_t:
		var longest := 1
		for ln in lbl.text.split("\n"):
			longest = maxi(longest, ln.length())
		bd.scale.x = clampf(float(longest) * 0.28, 0.75, 2.6) * (base_w / 0.26)

func _setup_counter_label() -> void:
	counter_label = Label3D.new()
	counter_label.name = "CounterLabel"
	counter_label.position = Vector3(0.00, 0.05, -0.05)
	counter_label.rotation_degrees = Vector3(-90, 0, 0)
	counter_label.font_size = 40
	counter_label.outline_size = 0
	counter_label.text = ""
	if BELEREN_FONT:
		counter_label.font = BELEREN_FONT
	front_face.add_child(counter_label)
	MagicRules.apply_label3d_shadow(counter_label, Vector3(0.012, -0.014, -0.002), 0.82)

func _setup_pt_badge() -> void:
	pt_badge_label = Label3D.new()
	pt_badge_label.name = "PTBadge"
	pt_badge_label.position = Vector3(0.22, 0.05, 0.35)
	pt_badge_label.rotation_degrees = Vector3(-90, 0, 0)
	pt_badge_label.font_size = 36
	pt_badge_label.outline_size = 0
	pt_badge_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pt_badge_label.pixel_size = 0.0025
	pt_badge_label.modulate = Color(1, 1, 0.8, 1)
	if BELEREN_FONT:
		pt_badge_label.font = BELEREN_FONT
	front_face.add_child(pt_badge_label)
	MagicRules.apply_label3d_shadow(pt_badge_label, Vector3(0.012, -0.014, -0.002), 0.85)
	_attach_bezier_backdrop(pt_badge_label, 0.24, 0.10, true)

	loyalty_badge_label = Label3D.new()
	loyalty_badge_label.name = "LoyaltyBadge"
	loyalty_badge_label.position = Vector3(0.22, 0.055, 0.35)
	loyalty_badge_label.rotation_degrees = Vector3(-90, 0, 0)
	loyalty_badge_label.font_size = 36
	loyalty_badge_label.outline_size = 0
	loyalty_badge_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	loyalty_badge_label.pixel_size = 0.0025
	loyalty_badge_label.modulate = Color(0.95, 0.82, 0.35, 1)
	loyalty_badge_label.visible = false
	if BELEREN_FONT:
		loyalty_badge_label.font = BELEREN_FONT
	front_face.add_child(loyalty_badge_label)
	MagicRules.apply_label3d_shadow(loyalty_badge_label, Vector3(0.012, -0.014, -0.002), 0.85)

func _setup_combat_badge() -> void:
	combat_badge_label = Label3D.new()
	combat_badge_label.name = "CombatBadge"
	combat_badge_label.position = Vector3(-0.22, 0.06, -0.35)
	combat_badge_label.rotation_degrees = Vector3(-90, 0, 0)
	combat_badge_label.font_size = 34
	combat_badge_label.outline_size = 0
	combat_badge_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	combat_badge_label.pixel_size = 0.0025
	combat_badge_label.visible = false
	if BELEREN_FONT:
		combat_badge_label.font = BELEREN_FONT
	front_face.add_child(combat_badge_label)
	MagicRules.apply_label3d_shadow(combat_badge_label, Vector3(0.012, -0.014, -0.002), 0.85)


func _setup_status_badge() -> void:
	status_badge_label = Label3D.new()
	status_badge_label.name = "StatusBadge"
	status_badge_label.position = Vector3(-0.20, 0.055, 0.35)
	status_badge_label.rotation_degrees = Vector3(-90, 0, 0)
	status_badge_label.font_size = 24
	status_badge_label.outline_size = 0
	status_badge_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	status_badge_label.pixel_size = 0.0022
	status_badge_label.modulate = Color(0.75, 0.92, 1.0, 1.0)
	status_badge_label.visible = false
	if BELEREN_FONT:
		status_badge_label.font = BELEREN_FONT
	front_face.add_child(status_badge_label)
	MagicRules.apply_label3d_shadow(status_badge_label, Vector3(0.010, -0.012, -0.002), 0.82)

func set_combat_status(status: String) -> void:
	if not combat_badge_label: return
	if status.is_empty():
		combat_badge_label.visible = false
		combat_badge_label.text = ""
		MagicRules.sync_label3d_shadow(combat_badge_label)
	else:
		combat_badge_label.visible = true
		combat_badge_label.text = status
		combat_badge_label.modulate = Color(1.0, 0.35, 0.3, 1.0) if status.begins_with("ATK") else Color(0.35, 0.75, 1.0, 1.0)
		MagicRules.sync_label3d_shadow(combat_badge_label)

func grant_layer_keyword(kw: String) -> void:
	var lower_kw := kw.to_lower()
	if not lower_kw in layer_granted_keywords:
		layer_granted_keywords.append(lower_kw)

var is_face_down: bool = false

func set_face_down(face_down: bool) -> void:
	is_face_down = face_down
	if shader_mat:
		if is_face_down:
			shader_mat.set_shader_parameter("front_tex", LOCAL_CARD_BACK)
		else:
			var tex := get_active_texture()
			if tex:
				shader_mat.set_shader_parameter("front_tex", tex)
	refresh_visual_status()

func has_keyword(kw: String) -> bool:
	if is_face_down:
		return kw.to_lower() == "ward" and has_meta("cast_disguise") and bool(get_meta("cast_disguise"))
	var lower_kw := kw.to_lower()
	if lower_kw == "indestructible" and has_meta("lost_indestructible_until_eot") and bool(get_meta("lost_indestructible_until_eot")):
		return false
	if lower_kw in layer_granted_keywords:
		return true
	if abilities_removed:
		return false
	var keywords: Array = parsed_abilities.get("keywords", [])
	return lower_kw in keywords

func get_active_oracle_text() -> String:
	return str(MagicRules.get_card_attribute(card_data, "oracle_text", "", active_face_index))

func get_active_texture() -> Texture2D:
	if active_face_index == 1 and stored_back_texture != null:
		return stored_back_texture
	return stored_front_texture

func transform_card(target_face: int = -1, fire_trigger: bool = true) -> void:
	if not MagicRules.has_multiple_faces(card_data): return
	var prev_face := active_face_index
	active_face_index = (1 - active_face_index) if target_face < 0 else clampi(target_face, 0, 1)
	if active_face_index == prev_face: return
	parsed_abilities = OracleParser.parse_oracle_text(get_active_oracle_text())
	_apply_face_texture()
	refresh_visual_status()
	if fire_trigger and is_on_battlefield:
		var eb := get_node_or_null("/root/EventBus")
		if eb and eb.has_method("play_sfx"): eb.play_sfx("flip")
		var main_n := get_tree().current_scene if get_tree() else null
		if main_n and main_n.has_method("check_and_queue_triggers"):
			main_n.check_and_queue_triggers("TRANSFORM", self)

func _apply_face_texture() -> void:
	if in_library: return
	var tex := get_active_texture()
	if tex and shader_mat:
		shader_mat.set_shader_parameter("front_tex", tex)
	elif active_face_index == 1 and stored_back_texture == null:
		_fetch_face_texture(1)

func reset_dynamic_stats() -> void:
	var base_pow: int = 2 if is_face_down else (layer_base_power_override if layer_base_power_override != -999 else MagicRules.get_base_power(card_data, active_face_index))
	var base_tou: int = 2 if is_face_down else (layer_base_toughness_override if layer_base_toughness_override != -999 else MagicRules.get_base_toughness(card_data, active_face_index))
	var final_pow: int = base_pow + plus_counters + layer_power_modifier + temp_power_modifier
	var final_tou: int = base_tou + plus_counters + layer_toughness_modifier + temp_toughness_modifier
	if layer_pt_switched or (has_meta("pt_switched") and bool(get_meta("pt_switched"))):
		var swap := final_pow
		final_pow = final_tou
		final_tou = swap
	dynamic_power = final_pow
	dynamic_toughness = final_tou

func refresh_visual_status() -> void:
	_apply_parsed_keywords()
	_refresh_keyword_flairs()
	reset_dynamic_stats()
	var is_creat := MagicRules.is_creature(card_data, active_face_index, self)
	if is_creat and is_on_battlefield:
		pt_badge_label.visible = true
		pt_badge_label.text = "%d/%d" % [dynamic_power, dynamic_toughness]
		var base_p_cmp: int = MagicRules.get_base_power(card_data, active_face_index)
		var base_t_cmp: int = MagicRules.get_base_toughness(card_data, active_face_index)
		if dynamic_power > base_p_cmp or dynamic_toughness > base_t_cmp:
			pt_badge_label.modulate = Color(0.45, 1.0, 0.55, 1.0)
		elif dynamic_power < base_p_cmp or dynamic_toughness < base_t_cmp:
			pt_badge_label.modulate = Color(1.0, 0.42, 0.38, 1.0)
		else:
			pt_badge_label.modulate = Color(1.0, 1.0, 0.8, 1.0)
		if marked_damage > 0:
			pt_badge_label.text += " (-%d)" % marked_damage
	else:
		pt_badge_label.visible = false
	MagicRules.sync_label3d_shadow(pt_badge_label)
	_sync_badge_backdrop(pt_badge_label, 0.24)

	if status_badge_label:
		if is_on_battlefield and bool(parsed_abilities.get("is_class", false)):
			status_badge_label.visible = true
			status_badge_label.text = "Lv.%d" % class_level
			MagicRules.sync_label3d_shadow(status_badge_label)
		else:
			status_badge_label.visible = false


func _input(event: InputEvent) -> void:
	if is_on_battlefield or not is_interactive:
		return
	if _mouse_drag_active:
		if event is InputEventMouseMotion:
			var m_ev := event as InputEventMouseMotion
			var dy: float = _mouse_down_pos.y - m_ev.position.y
			var dx: float = m_ev.position.x - _mouse_down_pos.x
			var main_n := get_tree().current_scene if get_tree() else null
			var in_hand_d: bool = main_n != null and "hand_cards" in main_n and (self in main_n.hand_cards)
			if in_hand_d and (absf(dx) > 6.0 or _hand_reordered) and absf(dx) > absf(dy) * 0.85:
				_hand_reordered = true
				set_meta("_dragging_in_hand", true)
				if active_tween and active_tween.is_valid():
					active_tween.kill()
				var cam := get_viewport().get_camera_3d()
				if cam:
					var drag_plane := Plane(-cam.global_basis.z, _drag_start_world_pos)
					var hit0: Variant = drag_plane.intersects_ray(cam.project_ray_origin(_drag_start_screen_pos), cam.project_ray_normal(_drag_start_screen_pos))
					var hit1: Variant = drag_plane.intersects_ray(cam.project_ray_origin(m_ev.position), cam.project_ray_normal(m_ev.position))
					if hit0 is Vector3 and hit1 is Vector3:
						var world_dx: float = (hit1 as Vector3).x - (hit0 as Vector3).x
						global_position.x = _drag_start_world_pos.x + world_dx
						position.y = 0.06
						position.z = 0.08
				var hc_arr: Array = main_n.hand_cards
				var my_i := hc_arr.find(self)
				if my_i > 0 and is_instance_valid(hc_arr[my_i - 1]) and position.x < (hc_arr[my_i - 1] as Node3D).position.x:
					card_reordered.emit(self, -1)
				elif my_i >= 0 and my_i < hc_arr.size() - 1 and is_instance_valid(hc_arr[my_i + 1]) and position.x > (hc_arr[my_i + 1] as Node3D).position.x:
					card_reordered.emit(self, 1)
				get_viewport().set_input_as_handled()
				return
			if front_face and dy > 0.0:
				front_face.position.y = front_face_rest_pos.y + clampf(dy * 0.0025, 0.0, 0.4)
			if dy >= 75.0 and dy > absf(dx) * 0.9:
				_mouse_drag_active = false
				if has_meta("_dragging_in_hand"): remove_meta("_dragging_in_hand")
				if front_face: front_face.position.y = front_face_rest_pos.y
				card_played.emit(self)
				get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				var dy_rel: float = _mouse_down_pos.y - mb.position.y
				var dist_rel: float = _mouse_down_pos.distance_to(mb.position)
				var was_reordered := _hand_reordered
				_mouse_drag_active = false
				if has_meta("_dragging_in_hand"): remove_meta("_dragging_in_hand")
				if front_face: front_face.position.y = front_face_rest_pos.y
				var main_node := get_tree().current_scene if get_tree() else null
				if was_reordered and main_node and main_node.get("zone_manager"):
					main_node.zone_manager.update_hand_positions(true)
				elif not was_reordered and dy_rel >= 55.0:
					card_played.emit(self)
				elif not was_reordered and dist_rel < 16.0:
					var in_hand: bool = main_node != null and "hand_cards" in main_node and (self in main_node.hand_cards)
					if not in_hand:
						card_clicked_on_battlefield.emit(self, MOUSE_BUTTON_LEFT)
				get_viewport().set_input_as_handled()
		return
	if not _touch_active:
		return
	if event is InputEventScreenDrag:
		var d_ev := event as InputEventScreenDrag
		if d_ev.index != _touch_index: return
		var swipe_up: float = _touch_down_pos.y - d_ev.position.y
		var dx_t: float = d_ev.position.x - _touch_down_pos.x
		var swipe_x: float = absf(dx_t)
		if front_face and swipe_up > 0.0:
			front_face.position.y = front_face_rest_pos.y + clampf(swipe_up * 0.0025, 0.0, 0.4)
		if swipe_up >= 75.0 and swipe_up > swipe_x * 0.9:
			_touch_active = false
			_long_press_fired = true
			if front_face: front_face.position.y = front_face_rest_pos.y
			card_played.emit(self)
			get_viewport().set_input_as_handled()
		elif swipe_x >= 46.0 and swipe_x > absf(swipe_up) * 1.15:
			_hand_reordered = true
			_long_press_fired = true
			_touch_down_pos.x = d_ev.position.x
			card_reordered.emit(self, -1 if dx_t < 0.0 else 1)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		var t_ev := event as InputEventScreenTouch
		if not t_ev.pressed and t_ev.index == _touch_index:
			var swipe_up: float = _touch_down_pos.y - t_ev.position.y
			_touch_active = false
			if front_face: front_face.position.y = front_face_rest_pos.y
			if not _long_press_fired and not _hand_reordered and swipe_up >= 75.0:
				card_played.emit(self)
				get_viewport().set_input_as_handled()

func _input_event(_camera: Camera3D, event: InputEvent, _position: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	if not is_interactive: return
	if event is InputEventScreenTouch:
		var t_ev := event as InputEventScreenTouch
		if t_ev.pressed:
			_touch_active = true
			_long_press_fired = false
			_hand_reordered = false
			_touch_index = t_ev.index
			_touch_down_pos = t_ev.position
			_touch_down_time_ms = Time.get_ticks_msec()
			card_hovered.emit(self)
		elif _touch_active and t_ev.index == _touch_index:
			var moved: float = t_ev.position.distance_to(_touch_down_pos)
			var swipe_up: float = _touch_down_pos.y - t_ev.position.y
			_touch_active = false
			if front_face: front_face.position.y = front_face_rest_pos.y
			if not _long_press_fired:
				if is_on_battlefield:
					if moved < 28.0:
						card_clicked_on_battlefield.emit(self, MOUSE_BUTTON_LEFT)
				else:
					if swipe_up >= 85.0:
						card_played.emit(self)
					elif moved < 28.0:
						var main_node := get_tree().current_scene if get_tree() else null
						var in_hand: bool = main_node != null and "hand_cards" in main_node and (self in main_node.hand_cards)
						if not in_hand:
							card_clicked_on_battlefield.emit(self, MOUSE_BUTTON_LEFT)
		return
	elif event is InputEventScreenDrag:
		var d_ev := event as InputEventScreenDrag
		if _touch_active and d_ev.index == _touch_index:
			if is_on_battlefield:
				if d_ev.position.distance_to(_touch_down_pos) > 28.0:
					_touch_active = false
			else:
				var swipe_up: float = _touch_down_pos.y - d_ev.position.y
				var swipe_x: float = absf(d_ev.position.x - _touch_down_pos.x)
				if front_face and swipe_up > 0.0:
					front_face.position.y = front_face_rest_pos.y + clampf(swipe_up * 0.002, 0.0, 0.35)
				if swipe_up >= 90.0 and swipe_up > swipe_x * 1.1:
					_touch_active = false
					_long_press_fired = true
					if front_face: front_face.position.y = front_face_rest_pos.y
					card_played.emit(self)
		return

	if event is InputEventMouseButton and event.pressed:
		if event.device == -1: return
		if is_on_battlefield:
			if event.button_index == MOUSE_BUTTON_RIGHT or (event.button_index == MOUSE_BUTTON_LEFT and event.shift_pressed):
				card_clicked_on_battlefield.emit(self, MOUSE_BUTTON_RIGHT)
			elif event.button_index == MOUSE_BUTTON_LEFT:
				card_clicked_on_battlefield.emit(self, MOUSE_BUTTON_LEFT)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			var main_node := get_tree().current_scene if get_tree() else null
			var in_hand: bool = main_node != null and "hand_cards" in main_node and (self in main_node.hand_cards)
			if not in_hand:
				card_clicked_on_battlefield.emit(self, MOUSE_BUTTON_RIGHT)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_mouse_drag_active = true; _drag_start_screen_pos = get_viewport().get_mouse_position(); _drag_start_world_pos = global_position
			_hand_reordered = false
			_mouse_down_pos = get_viewport().get_mouse_position()

func set_highlight(active: bool) -> void:
	is_highlighted = active
	if shader_mat:
		shader_mat.set_shader_parameter("outline_active", active)

func set_playable_glow(active: bool) -> void:
	if is_playable_glow == active: return
	is_playable_glow = active
	if shader_mat:
		shader_mat.set_shader_parameter("playable_sheen", active)

static var _TARGET_HIGHLIGHT_SHADER: Shader = null
var _target_hl_mesh: MeshInstance3D = null
var _target_hl_mat: ShaderMaterial = null

static func _get_target_highlight_shader() -> Shader:
	if _TARGET_HIGHLIGHT_SHADER == null:
		_TARGET_HIGHLIGHT_SHADER = Shader.new()
		_TARGET_HIGHLIGHT_SHADER.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 hl_color : source_color = vec4(0.24, 0.92, 0.42, 1.0);
void fragment() {
	vec2 p = abs(UV - vec2(0.5)) * 2.0;
	float edge = max(p.x, p.y);
	float outline = smoothstep(0.82, 0.96, edge) * (1.0 - smoothstep(0.97, 1.0, edge));
	float sheen = 0.18 * (1.0 - smoothstep(0.0, 0.95, edge));
	float pulse = 0.82 + 0.18 * sin(TIME * 3.8);
	ALBEDO = hl_color.rgb * 1.45;
	ALPHA = clamp((outline * 0.95 + sheen) * pulse * hl_color.a, 0.0, 1.0);
}"""
	return _TARGET_HIGHLIGHT_SHADER

func set_target_highlight(active: bool, col: Color = Color(0.24, 0.92, 0.42, 1.0)) -> void:
	if not active:
		if _target_hl_mesh and is_instance_valid(_target_hl_mesh):
			_target_hl_mesh.visible = false
		return
	if not front_face: return
	if _target_hl_mesh == null or not is_instance_valid(_target_hl_mesh):
		_target_hl_mesh = MeshInstance3D.new()
		_target_hl_mesh.name = "TargetHighlightOverlay"
		var qm := QuadMesh.new()
		qm.size = Vector2(0.68, 0.93)
		_target_hl_mesh.mesh = qm
		_target_hl_mesh.position = Vector3(0.0, 0.024, 0.0)
		_target_hl_mesh.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		_target_hl_mat = ShaderMaterial.new()
		_target_hl_mat.shader = _get_target_highlight_shader()
		_target_hl_mesh.material_override = _target_hl_mat
		front_face.add_child(_target_hl_mesh)
	if _target_hl_mat:
		_target_hl_mat.set_shader_parameter("hl_color", col)
	_target_hl_mesh.visible = true

func toggle_tap() -> void:
	if attached_to != null and is_instance_valid(attached_to): return
	if get_tree() and get_tree().current_scene and get_tree().current_scene.has_method("refresh_playable_card_glows"):
		get_tree().current_scene.call_deferred("refresh_playable_card_glows")
	var was_tapped := is_tapped
	is_tapped = not is_tapped
	if not was_tapped and is_tapped and is_on_battlefield and get_tree() and get_tree().current_scene and get_tree().current_scene.has_method("check_and_queue_triggers"):
		get_tree().current_scene.check_and_queue_triggers("BECOMES_TAPPED", self)
	var eb := get_node_or_null("/root/EventBus")
	if eb and eb.has_method("play_sfx"):
		eb.play_sfx("tap")
	if is_on_battlefield and get_tree() and get_tree().current_scene and get_tree().current_scene.has_method("dispatch_card_tap_delta"):
		get_tree().current_scene.dispatch_card_tap_delta(self)
	var target_y_rot := deg_to_rad(-90.0) if is_tapped else 0.0
	if active_tween and active_tween.is_running(): active_tween.kill()
	active_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	active_tween.tween_property(self, "rotation:y", target_y_rot, 0.25)

func make_active(data: Dictionary) -> void:
	in_library = false
	class_level = 1
	set_process(true)
	setup(data)
	if collision_shape: collision_shape.disabled = false

func set_sleeve_texture(tex: Texture2D) -> void:
	custom_sleeve_texture = tex
	var back_tex_to_use: Texture2D = custom_sleeve_texture if custom_sleeve_texture != null else LOCAL_CARD_BACK
	if shader_mat and back_tex_to_use:
		shader_mat.set_shader_parameter("back_tex", back_tex_to_use)
		if in_library:
			shader_mat.set_shader_parameter("front_tex", back_tex_to_use)

func _update_foil_shader() -> void:
	if shader_mat:
		var is_foil: bool = (not in_library) and bool(card_data.get("is_foil", false))
		shader_mat.set_shader_parameter("foil_amount", 1.0 if is_foil else 0.0)

func setup(data: Dictionary) -> void:
	card_data = data
	is_interactive = true
	parsed_abilities = OracleParser.parse_oracle_text(get_active_oracle_text())
	refresh_visual_status()
	_update_foil_shader()

	var cur_tex := get_active_texture()
	if cur_tex != null:
		shader_mat.set_shader_parameter("front_tex", cur_tex)
		return

	_fetch_face_texture(active_face_index)
	# Pre-cache back face texture for DFCs
	if MagicRules.has_multiple_faces(card_data) and (MagicRules.is_transform(card_data) or MagicRules.is_modal_dfc(card_data)):
		_fetch_face_texture(1)

func _get_face_image_url(face_idx: int) -> String:
	if MagicRules.has_multiple_faces(card_data):
		var f := MagicRules.get_face_data(card_data, face_idx)
		var f_url := str(f.get("image_url", ""))
		if not f_url.is_empty(): return f_url
		var uris: Dictionary = f.get("image_uris", {})
		var u := str(uris.get("normal", uris.get("small", "")))
		if not u.is_empty(): return u
	return str(card_data.get("image_url", ""))

func _fetch_face_texture(face_idx: int) -> void:
	var url := _get_face_image_url(face_idx)
	if url.is_empty(): return
	var cached_tex: Texture2D = CardManager.get_cached_image_texture(url)
	if cached_tex:
		if face_idx == 1 and (MagicRules.is_transform(card_data) or MagicRules.is_modal_dfc(card_data)):
			stored_back_texture = cached_tex
		else:
			stored_front_texture = cached_tex
		if face_idx == active_face_index and not in_library:
			shader_mat.set_shader_parameter("front_tex", cached_tex)
			card_texture_ready.emit(cached_tex)
		return

	var card_id := get_instance_id()
	if is_inside_tree() and CardManager.has_method("fetch_texture_deduped"):
		CardManager.fetch_texture_deduped(url, func(tex: Texture2D):
			var self_ref := instance_from_id(card_id)
			if not (self_ref and is_instance_valid(self_ref)) or tex == null: return
			if face_idx == 1 and (MagicRules.is_transform(card_data) or MagicRules.is_modal_dfc(card_data)):
				stored_back_texture = tex
			else:
				stored_front_texture = tex
			if active_face_index == face_idx and not in_library and shader_mat:
				shader_mat.set_shader_parameter("front_tex", tex)
			card_texture_ready.emit(tex)
		)
	elif face_idx == 0 and front_http_request and front_http_request.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED and is_inside_tree():
		front_http_request.request(url, ["User-Agent: MTGBrawlSim/1.0", "Accept: */*"])

func _apply_parsed_keywords() -> void:
	if has_keyword("haste"): has_summoning_sickness = false
	has_flying = has_keyword("flying")

func get_activated_abilities() -> Array:
	var out: Array = parsed_abilities.get("activated_abilities", []).duplicate()
	if not abilities_removed and has_meta("temp_granted_abilities"):
		var tga: Variant = get_meta("temp_granted_abilities")
		if tga is Dictionary:
			for ab_t in tga.get("activated_abilities", []):
				out.append(ab_t)
	if not abilities_removed:
		for l_ab in layer_granted_activated_abilities:
			out.append(l_ab)
		for att in attachments:
			if is_instance_valid(att) and "parsed_abilities" in att:
				if "abilities_removed" in att and bool(att.abilities_removed): continue
				for ga in att.parsed_abilities.get("granted_attachment_abilities", []):
					for ab in ga.get("activated_abilities", []):
						out.append(ab)
	return out

func get_triggered_abilities() -> Array:
	var out: Array = parsed_abilities.get("triggered_abilities", []).duplicate()
	if not abilities_removed and has_meta("temp_granted_abilities"):
		var tga2: Variant = get_meta("temp_granted_abilities")
		if tga2 is Dictionary:
			for tb_t in tga2.get("triggered_abilities", []):
				out.append(tb_t)
	if not abilities_removed:
		for att in attachments:
			if is_instance_valid(att) and "parsed_abilities" in att:
				if "abilities_removed" in att and bool(att.abilities_removed): continue
				for ga in att.parsed_abilities.get("granted_attachment_abilities", []):
					for tb in ga.get("triggered_abilities", []):
						out.append(tb)
	return out

func _on_front_request_completed(_result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if response_code == 200:
		var front_url := _get_face_image_url(0)
		var texture: Texture2D = CardManager.store_image_to_cache(front_url, body)
		if texture:
			stored_front_texture = texture
			card_texture_ready.emit(texture)
			if not in_library and active_face_index == 0:
				shader_mat.set_shader_parameter("front_tex", texture)

func setup_library() -> void:
	is_interactive = false; in_library = true; is_on_battlefield = false; is_tapped = false
	rotation = Vector3(0, 0, PI)
	force_unhover()
	set_highlight(false)
	set_playable_glow(false)
	set_target_highlight(false)
	set_combat_status("")
	if _flair_root:
		_flair_root.visible = false
		_flair_signature = ""
		for ch in _flair_root.get_children(): ch.queue_free()
		_flair_items.clear()
	if collision_shape: collision_shape.disabled = true
	_update_foil_shader()
	var back_tex_to_use: Texture2D = custom_sleeve_texture if custom_sleeve_texture != null else LOCAL_CARD_BACK
	if back_tex_to_use and shader_mat:
		shader_mat.set_shader_parameter("front_tex", back_tex_to_use)
		shader_mat.set_shader_parameter("back_tex", back_tex_to_use)

func _on_mouse_entered() -> void:
	if not is_interactive: return
	is_hovered = true
	card_hovered.emit(self)
	var parent := get_parent()
	if parent: parent.move_child(self, parent.get_child_count() - 1)
	var hover_target_pos := front_face_rest_pos
	if is_on_battlefield:
		hover_target_pos += Vector3(-0.15, 0.05, 0.0) if is_tapped else Vector3(0.0, 0.05, -0.15)
	else:
		hover_target_pos += Vector3(0.0, 0.05, -0.15)
	_tween_front_face_position(hover_target_pos, 0.15)

func _on_mouse_exited() -> void:
	if not is_interactive: return
	is_hovered = false
	card_unhovered.emit(self)
	_tween_front_face_position(front_face_rest_pos, 0.15)

func force_unhover() -> void:
	if is_hovered:
		is_hovered = false
		_tween_front_face_position(front_face_rest_pos, 0.15)

func _tween_front_face_position(target_pos: Vector3, duration: float) -> void:
	if hover_tween and hover_tween.is_running(): hover_tween.kill()
	hover_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	hover_tween.tween_property(front_face, "position", target_pos, duration)

func modify_counters(amount: int) -> void:
	if amount > 0 and is_on_battlefield and get_tree() and get_tree().current_scene:
		var eng := get_tree().current_scene
		if "battlefield_non_lands" in eng and eng.has_method("get_card_owner_id"):
			var my_owner: int = eng.get_card_owner_id(self)
			for p in eng.battlefield_lands + eng.battlefield_non_lands:
				if not is_instance_valid(p) or eng.get_card_owner_id(p) != my_owner: continue
				var pot := str(MagicRules.get_card_attribute(p.card_data, "oracle_text", "")).to_lower()
				if "would put one or more +1/+1 counters" in pot and "that many plus one" in pot:
					amount += 1
				if "would put one or more counters" in pot and "twice that many" in pot:
					amount *= 2
	counter_amount += amount
	if is_on_battlefield and get_tree() and get_tree().current_scene and get_tree().current_scene.has_method("dispatch_card_counters_delta"):
		get_tree().current_scene.dispatch_card_counters_delta(self)
	var eb := get_node_or_null("/root/EventBus")
	if eb and eb.has_method("play_sfx") and amount != 0:
		eb.play_sfx("counter_up" if amount > 0 else "counter_down")
	plus_counters = counter_amount
	_refresh_counter_label()
	refresh_visual_status()
	if amount != 0 and is_on_battlefield and get_tree() and get_tree().current_scene and get_tree().current_scene.has_method("spawn_floating_3d_text"):
		var col := Color(0.4, 0.95, 0.5) if amount > 0 else Color(0.95, 0.4, 0.4)
		get_tree().current_scene.spawn_floating_3d_text(self, "%+d/%+d" % [amount, amount], col)

func modify_named_counter(counter_type: String, delta: int) -> void:
	var eb := get_node_or_null("/root/EventBus")
	if eb and eb.has_method("play_sfx") and delta != 0:
		eb.play_sfx("counter_up" if delta > 0 else "counter_down")
	var key := counter_type.strip_edges().to_lower()
	if key.is_empty(): return
	var next_val: int = max(0, int(custom_counters.get(key, 0)) + delta)
	if next_val == 0:
		custom_counters.erase(key)
	else:
		custom_counters[key] = next_val
	if key == "loyalty" and get_tree() and get_tree().current_scene and get_tree().current_scene.has_method("refresh_playable_card_glows"):
		get_tree().current_scene.call_deferred("refresh_playable_card_glows")
	_refresh_counter_label()

func get_named_counter(counter_type: String) -> int:
	return int(custom_counters.get(counter_type.strip_edges().to_lower(), 0))

func _refresh_counter_label() -> void:
	if not counter_label: return
	var lines: Array[String] = []
	if counter_amount != 0:
		lines.append("%+d/%+d" % [counter_amount, counter_amount])
	for k in custom_counters.keys():
		if str(k) == "loyalty": continue
		lines.append("%s: %d" % [str(k).capitalize(), int(custom_counters[k])])
	counter_label.text = "\n".join(lines)
	MagicRules.sync_label3d_shadow(counter_label)
	if loyalty_badge_label and is_instance_valid(loyalty_badge_label):
		var loy_val: int = int(custom_counters.get("loyalty", 0))
		if custom_counters.has("loyalty") or (not card_data.is_empty() and MagicRules.is_planeswalker(card_data) and is_on_battlefield):
			loyalty_badge_label.text = "🛡 %d" % loy_val
			loyalty_badge_label.visible = true
			MagicRules.sync_label3d_shadow(loyalty_badge_label)
			var pt_vis: bool = pt_badge_label != null and pt_badge_label.visible
			loyalty_badge_label.position = Vector3(0.22, 0.055, 0.22) if pt_vis else Vector3(0.22, 0.055, 0.35)
		else:
			loyalty_badge_label.visible = false
	if counter_amount > 0:
		counter_label.modulate = Color(0.4, 0.9, 0.4, 1)
	elif counter_amount < 0:
		counter_label.modulate = Color(0.9, 0.4, 0.4, 1)
	elif custom_counters.has("shield"):
		counter_label.modulate = Color(0.48, 0.88, 1.0, 1)
	elif custom_counters.has("finality") or custom_counters.has("time"):
		counter_label.modulate = Color(0.84, 0.62, 1.0, 1)
	else:
		counter_label.modulate = Color(0.98, 0.84, 0.36, 1)

func clear_counters() -> void:
	counter_amount = 0; plus_counters = 0; marked_damage = 0; has_deathtouch_damage = false
	temp_power_modifier = 0; temp_toughness_modifier = 0
	custom_counters.clear()
	_refresh_counter_label()
	set_combat_status("")
	refresh_visual_status()

func mark_as_token() -> void:
	is_token = true
	var t_name := str(card_data.get("name", "Token")).to_lower()
	var t_type := MagicRules.get_card_type_line(card_data).to_lower()
	var badge_col := Color(0.4, 0.7, 1.0, 1)
	var tint_col := Color(0.18, 0.22, 0.30, 1.0)
	if "treasure" in t_name:
		badge_col = Color(1.0, 0.84, 0.28, 1.0); tint_col = Color(0.42, 0.31, 0.08, 1.0)
	elif "clue" in t_name:
		badge_col = Color(0.45, 0.88, 0.96, 1.0); tint_col = Color(0.12, 0.26, 0.34, 1.0)
	elif "food" in t_name:
		badge_col = Color(0.68, 0.94, 0.42, 1.0); tint_col = Color(0.20, 0.32, 0.12, 1.0)
	elif "map" in t_name:
		badge_col = Color(0.92, 0.78, 0.52, 1.0); tint_col = Color(0.32, 0.24, 0.14, 1.0)
	elif "blood" in t_name:
		badge_col = Color(0.96, 0.30, 0.32, 1.0); tint_col = Color(0.34, 0.08, 0.10, 1.0)
	elif "jace" in t_name and "planeswalker" in t_type:
		badge_col = Color(0.42, 0.74, 1.0, 1.0); tint_col = Color(0.10, 0.22, 0.42, 1.0)
	if token_label == null:
		token_label = Label3D.new()
		token_label.name = "TokenLabel"
		token_label.position = Vector3(0.0, 0.05, -0.14)
		token_label.rotation_degrees = Vector3(-90, 0, 0)
		token_label.font_size = 22; token_label.outline_size = 0
		if BELEREN_FONT: token_label.font = BELEREN_FONT
		front_face.add_child(token_label)
	token_label.position = Vector3(0.0, 0.05, -0.14)
	token_label.font_size = 22
	token_label.outline_size = 0
	token_label.text = "TOKEN"
	token_label.modulate = badge_col
	MagicRules.apply_label3d_shadow(token_label, Vector3(0.010, -0.012, -0.002), 0.80)
	if front_face and str(card_data.get("image_url", "")).is_empty():
		var f_mat := front_face.get_surface_override_material(0)
		if f_mat is StandardMaterial3D:
			(f_mat as StandardMaterial3D).albedo_color = tint_col
	if pt_badge_label and not ("creature" in t_type) and not ("planeswalker" in t_type):
		pt_badge_label.visible = false

func _on_phase_changed_trigger(new_phase: int) -> void:
	if not is_on_battlefield: return
	var oracle_text: String = get_active_oracle_text().to_lower()
	if new_phase == 1 and "at the beginning of your upkeep" in oracle_text:
		set_highlight(true)
		var t := create_tween()
		t.tween_property(self, "scale", Vector3(1.1, 1.1, 1.1), 0.3)
		t.chain().tween_property(self, "scale", Vector3.ONE, 0.3)
		t.chain().tween_callback(func(): set_highlight(false))

func _setup_damage_flash() -> void:
	if not front_face: return
	damage_flash_mesh = MeshInstance3D.new()
	damage_flash_mesh.name = "DamageFlashOverlay"
	var qm := QuadMesh.new()
	qm.size = Vector2(0.64, 0.89)
	damage_flash_mesh.mesh = qm
	damage_flash_mesh.position = Vector3(0.0, 0.025, 0.0)
	damage_flash_mesh.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	damage_flash_mat = StandardMaterial3D.new()
	damage_flash_mat.albedo_color = Color(1.0, 0.12, 0.12, 0.0)
	damage_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	damage_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	damage_flash_mesh.material_override = damage_flash_mat
	damage_flash_mesh.visible = false
	front_face.add_child(damage_flash_mesh)

var attack_lunge_tween: Tween = null

func play_attack_lunge(target_world_pos: Vector3, stop_short_dist: float = 0.28) -> float:
	if not front_face or not is_instance_valid(front_face): return 0.0
	if attack_lunge_tween and attack_lunge_tween.is_running():
		attack_lunge_tween.kill()
	var dir_w := target_world_pos - global_position
	dir_w.y = 0.0
	var horiz_dist := dir_w.length()
	if horiz_dist < 0.01:
		dir_w = Vector3(0.0, 0.0, -1.0)
	else:
		dir_w = dir_w / horiz_dist
	var local_dir := (global_transform.basis.inverse() * dir_w)
	local_dir.y = 0.0
	if local_dir.length_squared() > 0.0001:
		local_dir = local_dir.normalized()
	var p_cap := clampf(float(maxi(1, dynamic_power)), 1.0, 12.0)
	var weight_ratio := (p_cap - 1.0) / 11.0
	var windup_dist := lerpf(0.30, 0.58, weight_ratio)
	var windup_lift := lerpf(0.30, 0.56, weight_ratio)
	var windup_dur := lerpf(0.28, 0.48, weight_ratio)
	var pause_sec := lerpf(0.20, 0.62, weight_ratio)
	var strike_dist := maxf(0.35, horiz_dist - stop_short_dist)
	var strike_dur := clampf(lerpf(0.20, 0.34, weight_ratio) + strike_dist * 0.018, 0.22, 0.38)
	var return_dur := lerpf(0.38, 0.58, weight_ratio)
	var tilt_axis := Vector3.UP.cross(local_dir).normalized()
	if tilt_axis.length_squared() < 0.001:
		tilt_axis = Vector3.RIGHT
	var windup_rot := tilt_axis * deg_to_rad(lerpf(10.0, 22.0, weight_ratio))
	var strike_rot := -tilt_axis * deg_to_rad(lerpf(6.0, 12.0, weight_ratio))
	var windup_pos := front_face_rest_pos - local_dir * windup_dist + Vector3(0.0, windup_lift, 0.0)
	var strike_pos := front_face_rest_pos + local_dir * strike_dist + Vector3(0.0, 0.10, 0.0)
	attack_lunge_tween = create_tween()
	attack_lunge_tween.tween_property(front_face, "position", windup_pos, windup_dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	attack_lunge_tween.parallel().tween_property(front_face, "rotation", windup_rot, windup_dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	attack_lunge_tween.tween_interval(pause_sec)
	attack_lunge_tween.tween_property(front_face, "position", strike_pos, strike_dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	attack_lunge_tween.parallel().tween_property(front_face, "rotation", strike_rot, strike_dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	attack_lunge_tween.tween_property(front_face, "position", front_face_rest_pos, return_dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	attack_lunge_tween.parallel().tween_property(front_face, "rotation", Vector3.ZERO, return_dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return windup_dur + pause_sec + strike_dur + return_dur

var _exiled_sheen_mesh: MeshInstance3D = null

func set_hand_light_layer(in_hand: bool) -> void:
	if front_face:
		front_face.layers = 3 if in_hand else 1


func set_exiled_under_tint(darkened: bool) -> void:
	if front_face:
		var f_mat := front_face.get_surface_override_material(0)
		if f_mat is StandardMaterial3D:
			(f_mat as StandardMaterial3D).albedo_color = Color(0.55, 0.55, 0.62, 1.0) if darkened else Color(1.0, 1.0, 1.0, 1.0)
		if darkened:
			if _exiled_sheen_mesh == null or not is_instance_valid(_exiled_sheen_mesh):
				_exiled_sheen_mesh = MeshInstance3D.new()
				var qm := QuadMesh.new()
				qm.size = Vector2(0.64, 0.89)
				_exiled_sheen_mesh.mesh = qm
				_exiled_sheen_mesh.position = Vector3(0.0, 0.005, 0.0)
				_exiled_sheen_mesh.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
				var smat := StandardMaterial3D.new()
				smat.albedo_color = Color(0.03, 0.03, 0.07, 0.54)
				smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				smat.render_priority = 1
				_exiled_sheen_mesh.material_override = smat
				front_face.add_child(_exiled_sheen_mesh)
			_exiled_sheen_mesh.visible = true
		elif _exiled_sheen_mesh != null and is_instance_valid(_exiled_sheen_mesh):
			_exiled_sheen_mesh.visible = false

func play_damage_flash() -> void:
	if damage_flash_mesh and damage_flash_mat:
		if damage_flash_tween and damage_flash_tween.is_running():
			damage_flash_tween.kill()
		damage_flash_mesh.visible = true
		damage_flash_mat.albedo_color = Color(1.0, 0.12, 0.12, 0.68)
		damage_flash_tween = create_tween()
		damage_flash_tween.tween_property(damage_flash_mat, "albedo_color:a", 0.0, 0.50).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		damage_flash_tween.tween_callback(func():
			if damage_flash_mesh and is_instance_valid(damage_flash_mesh):
				damage_flash_mesh.visible = false
		)

	if front_face:
		if damage_shake_tween and damage_shake_tween.is_running():
			damage_shake_tween.kill()
		front_face.position = front_face_rest_pos
		damage_shake_tween = create_tween()
		damage_shake_tween.tween_property(front_face, "position:x", front_face_rest_pos.x + 0.045, 0.045)
		damage_shake_tween.tween_property(front_face, "position:x", front_face_rest_pos.x - 0.045, 0.055)
		damage_shake_tween.tween_property(front_face, "position:x", front_face_rest_pos.x + 0.025, 0.045)
		damage_shake_tween.tween_property(front_face, "position:x", front_face_rest_pos.x, 0.05)

func _process(delta: float) -> void:
	if in_library and not _touch_active:
		set_process(false)
		return
	if _touch_active and not _long_press_fired and Time.get_ticks_msec() - _touch_down_time_ms >= 420:
		_long_press_fired = true
		_touch_active = false
		if is_on_battlefield:
			card_clicked_on_battlefield.emit(self, MOUSE_BUTTON_RIGHT)
		else:
			card_hovered.emit(self)
	if not front_face: return
	_fly_phase += delta * 2.4
	if not (is_on_battlefield and has_custom_status("Monstrous")) and not front_face.scale.is_equal_approx(Vector3.ONE):
		front_face.scale = front_face.scale.lerp(Vector3.ONE, minf(1.0, delta * 10.0))
	var is_lunging: bool = attack_lunge_tween != null and attack_lunge_tween.is_running()
	if not is_lunging:
		if is_on_battlefield and has_flying and not is_hovered and not in_library:
			var bob_y: float = front_face_rest_pos.y + 0.14 + sin(_fly_phase) * 0.032
			if not (hover_tween and hover_tween.is_running()):
				front_face.position.y = lerpf(front_face.position.y, bob_y, minf(1.0, delta * 8.0))
			front_face.rotation.z = sin(_fly_phase * 0.72) * deg_to_rad(3.5)
			front_face.rotation.x = cos(_fly_phase * 0.55) * deg_to_rad(2.2)
		else:
			if not front_face.rotation.is_zero_approx():
				front_face.rotation = front_face.rotation.lerp(Vector3.ZERO, minf(1.0, delta * 10.0))
			if not is_hovered and not (hover_tween and hover_tween.is_running()) and not is_equal_approx(front_face.position.y, front_face_rest_pos.y):
				front_face.position.y = lerpf(front_face.position.y, front_face_rest_pos.y, minf(1.0, delta * 10.0))

	if _flair_root and _flair_root.visible and not _flair_items.is_empty():
		for item in _flair_items:
			var node: Node3D = item["node"]
			if not is_instance_valid(node): continue
			var mode: String = item["mode"]
			var speed: float = item["speed"]
			var phase: float = _fly_phase * speed + float(item["offset"])
			if mode == "orbit":
				node.position = Vector3(cos(phase) * float(item["rx"]), float(item["y"]) + sin(phase * 1.7) * 0.02, sin(phase) * float(item["rz"]))
			elif mode == "pulse":
				var s: float = 1.0 + sin(phase) * float(item["amp"])
				node.scale = Vector3(s, 1.0, s)
			elif mode == "slash":
				node.position.x = sin(phase) * 0.28
				node.rotation.y = phase * 1.5
			elif mode == "glint":
				var g: float = maxf(0.0, sin(phase))
				node.scale = Vector3.ONE * (0.4 + g * 0.9)
			elif mode == "spin":
				node.rotation.y = phase * 0.85
				node.position.y = float(item["y"]) + sin(phase * 1.4) * 0.018
			elif mode == "breathe":
				var b: float = 1.0 + sin(phase) * 0.035
				front_face.scale = Vector3(b, 1.0, b)

func _setup_flair_root() -> void:
	if not front_face: return
	_flair_root = Node3D.new()
	_flair_root.name = "KeywordFlairs"
	front_face.add_child(_flair_root)

static var _AURA_SHADER: Shader = null
static var _MOTE_SHADER: Shader = null
static var _TRAMPLE_SHADER: Shader = null
static var _STAR_GLYPH_SHADER: Shader = null
static var _SHEEN_SHADER: Shader = null

static func _get_trample_shader() -> Shader:
	if _TRAMPLE_SHADER == null:
		_TRAMPLE_SHADER = Shader.new()
		_TRAMPLE_SHADER.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 trample_color : source_color = vec4(0.80, 0.32, 0.10, 0.88);
void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float circle_mask = (1.0 - smoothstep(0.72, 1.0, r)) * smoothstep(0.18, 0.42, r);
	float crack_a = abs(sin(ang * 7.0 + sin(r * 10.0) * 1.1));
	float crack_b = abs(sin(ang * 13.0 - r * 6.0));
	float cracks = smoothstep(0.22, 0.03, crack_a * 0.7 + crack_b * 0.3);
	float wave = fract(r * 1.8 - TIME * 0.85);
	float shock = smoothstep(0.0, 0.25, wave) * (1.0 - smoothstep(0.35, 0.85, wave));
	float intensity = clamp(circle_mask * (0.35 + 0.65 * shock + 0.85 * cracks), 0.0, 1.0);
	ALBEDO = trample_color.rgb * (1.1 + 0.6 * cracks + 0.4 * shock);
	ALPHA = clamp(intensity * trample_color.a, 0.0, 1.0);
}"""
	return _TRAMPLE_SHADER

static func _get_star_glyph_shader() -> Shader:
	if _STAR_GLYPH_SHADER == null:
		_STAR_GLYPH_SHADER = Shader.new()
		_STAR_GLYPH_SHADER.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 glyph_color : source_color = vec4(0.76, 0.50, 1.0, 0.95);
uniform float star_points = 5.0;
void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x) + TIME * 0.55;
	float star_r = 0.52 + 0.32 * cos(ang * star_points);
	float ring = smoothstep(0.11, 0.02, abs(r - star_r));
	float inner_halo = exp(-abs(r - star_r) * 7.5) * 0.55;
	float center_dot = exp(-r * r * 18.0) * 0.35;
	float pulse = 0.82 + 0.18 * sin(TIME * 2.6);
	float mask = (1.0 - smoothstep(0.88, 1.0, r));
	ALBEDO = glyph_color.rgb * 1.45;
	ALPHA = clamp((ring + inner_halo + center_dot) * mask * pulse * glyph_color.a, 0.0, 1.0);
}"""
	return _STAR_GLYPH_SHADER

static func _get_sheen_shader() -> Shader:
	if _SHEEN_SHADER == null:
		_SHEEN_SHADER = Shader.new()
		_SHEEN_SHADER.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 sheen_color : source_color = vec4(0.86, 0.92, 1.0, 0.85);
void fragment() {
	vec2 p = abs(UV - vec2(0.5)) * 2.0;
	float rim = smoothstep(0.68, 0.98, max(p.x, p.y)) * 0.22;
	float cycle = mod(TIME, 3.2);
	float wipe_t = clamp(cycle / 0.55, 0.0, 1.0);
	float active_wipe = step(cycle, 0.60);
	float diag = (UV.x * 0.72 + UV.y * 0.55);
	float wipe_pos = mix(-0.35, 1.55, wipe_t);
	float band = smoothstep(0.16, 0.0, abs(diag - wipe_pos)) * active_wipe;
	float base_sheen = 0.06 + 0.03 * sin(TIME * 1.8);
	ALBEDO = sheen_color.rgb * (1.1 + band * 1.4);
	ALPHA = clamp((base_sheen + rim + band * 0.65) * sheen_color.a, 0.0, 1.0);
}"""
	return _SHEEN_SHADER

static func _get_aura_shader() -> Shader:
	if _AURA_SHADER == null:
		_AURA_SHADER = Shader.new()
		_AURA_SHADER.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 aura_color : source_color = vec4(1.0, 0.8, 0.3, 0.6);
uniform float pulse_speed = 1.6;
uniform float wave_freq = 4.0;
uniform float edge_softness = 0.20;
void fragment() {
	vec2 p = abs(UV - vec2(0.5)) * 2.0;
	float box_d = max(p.x, p.y);
	float outer_fade = 1.0 - smoothstep(1.0 - edge_softness, 1.0, box_d);
	float inner_fade = smoothstep(0.52, 0.86, box_d);
	float rim = outer_fade * inner_fade;
	float ang = atan(UV.y - 0.5, UV.x - 0.5);
	float wave = 0.72 + 0.28 * sin(ang * wave_freq + TIME * pulse_speed * 2.2);
	float breathe = 0.80 + 0.20 * sin(TIME * pulse_speed);
	ALBEDO = aura_color.rgb * (1.1 + 0.35 * wave);
	ALPHA = clamp(rim * aura_color.a * wave * breathe, 0.0, 1.0);
}"""
	return _AURA_SHADER

static func _get_mote_shader() -> Shader:
	if _MOTE_SHADER == null:
		_MOTE_SHADER = Shader.new()
		_MOTE_SHADER.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 mote_color : source_color = vec4(1.0, 0.6, 0.2, 0.9);
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float glow = exp(-d * d * 3.8) * (1.0 - smoothstep(0.75, 1.0, d));
	ALBEDO = mote_color.rgb * 1.4;
	ALPHA = clamp(glow * mote_color.a, 0.0, 1.0);
}"""
	return _MOTE_SHADER

func _add_flair_mote(col: Color, radius: float, mode: String, speed: float, offset: float, rx: float = 0.34, rz: float = 0.46, y: float = 0.04) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(radius * 3.4, radius * 3.4)
	mi.mesh = qm
	var mat := ShaderMaterial.new()
	mat.shader = _get_mote_shader()
	mat.set_shader_parameter("mote_color", col)
	mi.material_override = mat
	mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	mi.position = Vector3(rx, y, 0.0)
	_flair_root.add_child(mi)
	_flair_items.append({"node": mi, "mode": mode, "speed": speed, "offset": offset, "rx": rx, "rz": rz, "y": y, "amp": 0.15})

func _add_flair_ring(col: Color, size: Vector2, y: float, mode: String, speed: float, amp: float = 0.04, wave_freq: float = 4.0) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size * 1.12
	mi.mesh = qm
	mi.position = Vector3(0.0, y, 0.0)
	mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = _get_aura_shader()
	mat.set_shader_parameter("aura_color", col)
	mat.set_shader_parameter("pulse_speed", speed)
	mat.set_shader_parameter("wave_freq", wave_freq)
	mi.material_override = mat
	_flair_root.add_child(mi)
	_flair_items.append({"node": mi, "mode": mode, "speed": speed, "offset": 0.0, "rx": 0.0, "rz": 0.0, "y": y, "amp": amp})

func _add_flair_blade(col: Color, offset: float) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.11, 0.015, 0.03)
	mi.mesh = bm
	mi.position = Vector3(0.0, 0.045, -0.44)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	_flair_root.add_child(mi)
	_flair_items.append({"node": mi, "mode": "slash", "speed": 1.6, "offset": offset, "rx": 0.0, "rz": 0.0, "y": 0.045, "amp": 0.0})

func _add_trample_cracks(col: Color) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.95, 0.95)
	mi.mesh = qm
	mi.position = Vector3(0.0, -0.008, 0.0)
	mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = _get_trample_shader()
	mat.set_shader_parameter("trample_color", col)
	mi.material_override = mat
	_flair_root.add_child(mi)

func _add_star_glyph(col: Color, points: int, y: float = 0.068, size_val: float = 0.44) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size_val, size_val)
	mi.mesh = qm
	mi.position = Vector3(0.0, y, 0.0)
	mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = _get_star_glyph_shader()
	mat.set_shader_parameter("glyph_color", col)
	mat.set_shader_parameter("star_points", float(points))
	mi.material_override = mat
	_flair_root.add_child(mi)
	_flair_items.append({"node": mi, "mode": "pulse", "speed": 1.4, "offset": 0.0, "rx": 0.0, "rz": 0.0, "y": y, "amp": 0.06})

func _add_indestructible_sheen() -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.64, 0.89)
	mi.mesh = qm
	mi.position = Vector3(0.0, 0.022, 0.0)
	mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = _get_sheen_shader()
	mat.set_shader_parameter("sheen_color", Color(0.86, 0.92, 1.0, 0.85))
	mi.material_override = mat
	_flair_root.add_child(mi)

func _add_defender_wall() -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.56, 0.045, 0.035)
	mi.mesh = bm
	mi.position = Vector3(0.0, 0.032, -0.45)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.56, 0.66, 0.80, 0.90)
	mat.emission_enabled = true
	mat.emission = Color(0.45, 0.58, 0.78)
	mat.emission_energy_multiplier = 0.45
	mat.metallic = 0.45
	mat.roughness = 0.35
	mi.material_override = mat
	_flair_root.add_child(mi)

func _add_flair_torus(col: Color, inner_r: float, outer_r: float, y: float, speed: float) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = inner_r
	tm.outer_radius = outer_r
	tm.rings = 20
	tm.ring_segments = 10
	mi.mesh = tm
	mi.position = Vector3(0.0, y, -0.25)
	mi.rotation_degrees = Vector3(65.0, 0.0, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 0.65
	mat.metallic = 0.75
	mat.roughness = 0.20
	mi.material_override = mat
	_flair_root.add_child(mi)
	_flair_items.append({"node": mi, "mode": "spin", "speed": speed, "offset": 0.0, "rx": 0.0, "rz": 0.0, "y": y, "amp": 0.0})

func _refresh_keyword_flairs() -> void:
	if not _flair_root: return
	if in_library:
		_flair_root.visible = false
		_flair_signature = ""
		return
	var has_gy_play := (not is_on_battlefield and not in_library) and (
		not str(parsed_abilities.get("flashback_cost", "")).is_empty()
		or not str(parsed_abilities.get("escape_cost", "")).is_empty()
		or not str(parsed_abilities.get("unearth_cost", "")).is_empty()
	)
	var active := (is_on_battlefield and not in_library) or has_gy_play
	_flair_root.visible = active
	if not active: return

	var kws: Array[String] = []
	for kw in ["flying", "first strike", "double strike", "deathtouch", "trample", "vigilance", "lifelink", "haste", "reach", "indestructible", "hexproof", "shroud", "ward", "menace", "flash", "defender"]:
		if has_keyword(kw):
			kws.append(kw)
	var is_creat := MagicRules.is_creature(card_data, active_face_index, self)
	var is_sick := is_on_battlefield and is_creat and has_summoning_sickness and not has_keyword("haste")
	var is_goaded := is_on_battlefield and goaded_by_player_id > 0
	var prot_arr: Array = parsed_abilities.get("protection_from", [])
	var has_prot := is_on_battlefield and not prot_arr.is_empty()
	var c_stats := custom_statuses.duplicate()

	var sig := "%s|sick:%s|goad:%s|prot:%s|gy:%s|cs:%s" % [",".join(kws), str(is_sick), str(is_goaded), str(has_prot), str(has_gy_play), ",".join(c_stats)]
	if sig == _flair_signature: return
	_flair_signature = sig

	for ch in _flair_root.get_children():
		ch.queue_free()
	_flair_items.clear()

	if has_gy_play and not is_on_battlefield:
		_add_flair_ring(Color(0.25, 0.95, 0.85, 0.55), Vector2(0.72, 0.97), -0.004, "pulse", 1.5, 0.025, 3.0)
		return

	# Soft Feathered Keyword Auras, Glyphs & Creative Particle Accents
	if "indestructible" in kws:
		_add_indestructible_sheen()
	if "hexproof" in kws:
		_add_star_glyph(Color(0.76, 0.50, 1.0, 0.95), 5, 0.070, 0.46)
	if "shroud" in kws:
		_add_star_glyph(Color(0.38, 0.12, 0.62, 0.95), 6, 0.075, 0.46)
	if "ward" in kws:
		_add_flair_ring(Color(0.28, 0.86, 1.0, 0.62), Vector2(0.75, 1.00), -0.005, "pulse", 1.6, 0.025, 8.0)
	if "vigilance" in kws:
		_add_star_glyph(Color(1.0, 0.95, 0.68, 0.72), 4, 0.055, 0.34)
	if "defender" in kws:
		_add_defender_wall()
	# Flying uses floating/bobbing animation in _process only (no underglow)
	if "trample" in kws:
		_add_trample_cracks(Color(0.80, 0.32, 0.10, 0.90))

	if "haste" in kws:
		_add_flair_mote(Color(1.0, 0.42, 0.12, 0.95), 0.046, "orbit", 3.0, 0.0, 0.36, 0.48, 0.045)
		_add_flair_mote(Color(1.0, 0.72, 0.22, 0.90), 0.038, "orbit", 3.0, PI * 0.66, 0.36, 0.48, 0.045)
		_add_flair_mote(Color(1.0, 0.52, 0.16, 0.88), 0.032, "orbit", 3.0, PI * 1.33, 0.36, 0.48, 0.045)
	if "deathtouch" in kws:
		_add_flair_mote(Color(0.25, 0.96, 0.38, 0.92), 0.036, "orbit", 1.25, 0.5, 0.34, 0.46, 0.04)
		_add_flair_mote(Color(0.68, 0.25, 0.96, 0.90), 0.030, "orbit", 1.25, 0.5 + PI, 0.34, 0.46, 0.04)
	if "lifelink" in kws:
		_add_flair_mote(Color(1.0, 0.76, 0.88, 0.92), 0.034, "orbit", 1.35, 1.0, 0.32, 0.44, 0.06)
		_add_flair_mote(Color(1.0, 0.94, 0.62, 0.90), 0.028, "orbit", 1.35, 1.0 + PI, 0.32, 0.44, 0.06)
	if "double strike" in kws:
		_add_flair_blade(Color(1.0, 0.85, 0.25, 0.95), 0.0)
		_add_flair_blade(Color(1.0, 0.96, 0.65, 0.95), PI)
	elif "first strike" in kws:
		_add_flair_blade(Color(1.0, 0.82, 0.25, 0.92), 0.0)
	if "menace" in kws:
		_add_flair_mote(Color(1.0, 0.14, 0.18, 0.95), 0.042, "glint", 2.0, 0.0, 0.31, 0.43, 0.05)
		_add_flair_mote(Color(1.0, 0.14, 0.18, 0.95), 0.042, "glint", 2.0, PI, -0.31, 0.43, 0.05)
	if "reach" in kws:
		_add_flair_mote(Color(0.28, 0.94, 0.68, 0.92), 0.038, "glint", 1.6, 0.7, 0.0, -0.46, 0.09)
	if "flash" in kws:
		_add_flair_mote(Color(0.38, 0.94, 1.0, 0.95), 0.048, "glint", 3.4, 0.0, 0.28, -0.42, 0.065)

	# Creature Status Animations
	if is_sick:
		_add_flair_mote(Color(0.68, 0.70, 0.75, 0.78), 0.040, "orbit", 0.65, 0.0, 0.24, 0.34, 0.085)
		_add_flair_mote(Color(0.52, 0.55, 0.60, 0.68), 0.032, "orbit", 0.65, PI, 0.24, 0.34, 0.115)
	if is_goaded:
		_add_flair_ring(Color(1.0, 0.18, 0.12, 0.68), Vector2(0.76, 1.01), -0.004, "pulse", 3.2, 0.04, 6.0)
	if has_prot:
		_add_flair_ring(Color(0.88, 0.96, 1.0, 0.58), Vector2(0.75, 1.00), -0.003, "pulse", 1.5, 0.02, 5.0)
	if has_custom_status("Ring-bearer"):
		_add_flair_torus(Color(1.0, 0.84, 0.22, 0.95), 0.08, 0.12, 0.14, 1.4)
	if has_custom_status("Renowned"):
		_add_flair_mote(Color(1.0, 0.92, 0.45, 0.95), 0.026, "orbit", 1.2, 0.0, 0.26, 0.38, 0.10)
		_add_flair_mote(Color(1.0, 0.98, 0.85, 0.90), 0.022, "orbit", 1.2, PI, 0.26, 0.38, 0.10)
	if has_custom_status("Monstrous"):
		_add_flair_ring(Color(0.78, 0.18, 0.65, 0.62), Vector2(0.78, 1.03), -0.006, "pulse", 1.8, 0.035, 5.0)
		_flair_items.append({"node": front_face, "mode": "breathe", "speed": 1.3, "offset": 0.0, "rx": 0.0, "rz": 0.0, "y": 0.0, "amp": 0.035})
	if has_custom_status("Suspected"):
		_add_flair_ring(Color(1.0, 0.72, 0.15, 0.55), Vector2(0.72, 0.97), -0.004, "pulse", 2.1, 0.025, 4.0)
		_add_flair_mote(Color(1.0, 0.80, 0.20, 0.92), 0.028, "glint", 2.4, 0.0, 0.0, -0.35, 0.10)
	if has_custom_status("Saddled"):
		_add_flair_mote(Color(0.35, 0.88, 0.48, 0.88), 0.024, "glint", 1.4, 0.0, -0.30, 0.0, 0.05)
		_add_flair_mote(Color(0.35, 0.88, 0.48, 0.88), 0.024, "glint", 1.4, 0.0, 0.30, 0.0, 0.05)

func toggle_custom_status(status_name: String) -> void:
	var key := status_name.strip_edges()
	if key.is_empty(): return
	var found_idx := -1
	for i in range(custom_statuses.size()):
		if custom_statuses[i].to_lower() == key.to_lower():
			found_idx = i; break
	if found_idx >= 0:
		custom_statuses.remove_at(found_idx)
	else:
		custom_statuses.append(key)
	refresh_visual_status()

func has_custom_status(status_name: String) -> bool:
	var low := status_name.strip_edges().to_lower()
	for s in custom_statuses:
		if s.to_lower() == low: return true
	return false
