class_name Card3D
extends Area3D

signal card_played(card_node: Node3D)
signal card_reordered(card_node: Node3D, dir: int)
signal card_hovered(card_node: Node3D)
signal card_unhovered(card_node: Node3D)
signal card_clicked_on_battlefield(card_node: Node3D, button_index: int)
signal card_texture_ready(texture: Texture2D)

const CARD_SHADER = preload("res://card_shader.gdshader")
static var _default_card_back_tex: Texture2D = null

static func get_default_card_back_texture() -> Texture2D:
	if _default_card_back_tex != null:
		return _default_card_back_tex
	var w := 256
	var h := 356
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var cx := float(w) * 0.5
	var cy := float(h) * 0.5
	var c_outer := Color(0.055, 0.085, 0.165, 1.0)
	var c_inner := Color(0.115, 0.215, 0.425, 1.0)
	var c_gold := Color(0.92, 0.78, 0.42, 1.0)
	var c_ember := Color(0.90, 0.36, 0.12, 1.0)
	for y in range(h):
		for x in range(w):
			var nx := (float(x) - cx) / cx
			var ny := (float(y) - cy) / cy
			var rad := sqrt(nx * nx + ny * ny)
			var bg := c_inner.lerp(c_outer, clampf(rad * 0.88, 0.0, 1.0))
			var b1 := (x >= 10 and x <= w - 11 and y >= 10 and y <= h - 11) and (x < 14 or x > w - 15 or y < 14 or y > h - 15)
			var b2 := (x >= 20 and x <= w - 21 and y >= 20 and y <= h - 21) and (x < 22 or x > w - 23 or y < 22 or y > h - 23)
			var dx := absf(float(x) - cx)
			var dy := absf(float(y) - cy)
			var d_ring := sqrt(dx * dx + dy * dy)
			var diamond := dx * 1.15 + dy * 0.72
			if b1 or b2:
				img.set_pixel(x, y, c_gold)
			elif diamond < 24.0:
				img.set_pixel(x, y, c_ember.lerp(c_gold, clampf(1.0 - diamond / 24.0, 0.0, 0.65)))
			elif absf(d_ring - 56.0) < 2.2 or absf(d_ring - 44.0) < 1.3:
				img.set_pixel(x, y, c_gold)
			else:
				img.set_pixel(x, y, bg)
	_default_card_back_tex = ImageTexture.create_from_image(img)
	return _default_card_back_tex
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
var regeneration_shields: int = 0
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

	var back_tex_to_use: Texture2D = custom_sleeve_texture if custom_sleeve_texture != null else get_default_card_back_texture()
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
	mi.visible = false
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
	pt_badge_label.visible = false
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
			shader_mat.set_shader_parameter("front_tex", get_default_card_back_texture())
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
	if lower_kw == "menace" and has_custom_status("Suspected"):
		return true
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
	if is_creat and is_on_battlefield and not in_library:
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
		elif is_on_battlefield and not card_data.is_empty() and MagicRules.is_room(card_data):
			status_badge_label.visible = true
			if unlocked_rooms.size() >= 2:
				status_badge_label.text = "Doors 1+2"
			elif unlocked_rooms.size() == 1:
				status_badge_label.text = "Door %d" % (int(unlocked_rooms[0]) + 1)
			else:
				status_badge_label.text = "Locked"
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
		var main_n := get_tree().current_scene if get_tree() else null
		var in_hand_d: bool = main_n != null and "hand_cards" in main_n and (self in main_n.hand_cards)
		if in_hand_d and (swipe_x > 6.0 or _hand_reordered) and swipe_x > absf(swipe_up) * 0.85:
			_hand_reordered = true
			_long_press_fired = true
			set_meta("_dragging_in_hand", true)
			if active_tween and active_tween.is_valid():
				active_tween.kill()
			var cam := get_viewport().get_camera_3d()
			if cam:
				var drag_plane := Plane(-cam.global_basis.z, _drag_start_world_pos)
				var hit0: Variant = drag_plane.intersects_ray(cam.project_ray_origin(_drag_start_screen_pos), cam.project_ray_normal(_drag_start_screen_pos))
				var hit1: Variant = drag_plane.intersects_ray(cam.project_ray_origin(d_ev.position), cam.project_ray_normal(d_ev.position))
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
		if front_face and swipe_up > 0.0:
			front_face.position.y = front_face_rest_pos.y + clampf(swipe_up * 0.0025, 0.0, 0.4)
		if swipe_up >= 75.0 and swipe_up > swipe_x * 0.9:
			_touch_active = false
			_long_press_fired = true
			if has_meta("_dragging_in_hand"): remove_meta("_dragging_in_hand")
			if front_face: front_face.position.y = front_face_rest_pos.y
			card_played.emit(self)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		var t_ev := event as InputEventScreenTouch
		if not t_ev.pressed and t_ev.index == _touch_index:
			var swipe_up: float = _touch_down_pos.y - t_ev.position.y
			var was_reordered := _hand_reordered
			_touch_active = false
			if has_meta("_dragging_in_hand"): remove_meta("_dragging_in_hand")
			if front_face: front_face.position.y = front_face_rest_pos.y
			var main_node := get_tree().current_scene if get_tree() else null
			if was_reordered and main_node and main_node.get("zone_manager"):
				main_node.zone_manager.update_hand_positions(true)
				get_viewport().set_input_as_handled()
			elif not _long_press_fired and not was_reordered and swipe_up >= 75.0:
				card_played.emit(self)
				get_viewport().set_input_as_handled()

func _input_event(_camera: Camera3D, event: InputEvent, _position: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	if not is_interactive: return
	var _eng_chk := get_tree().current_scene if get_tree() else null
	if _eng_chk and _eng_chk.has_method("is_table_interaction_blocked") and _eng_chk.is_table_interaction_blocked(): return
	if event is InputEventScreenTouch:
		var t_ev := event as InputEventScreenTouch
		if t_ev.pressed:
			_touch_active = true
			_long_press_fired = false
			_hand_reordered = false
			_touch_index = t_ev.index
			_touch_down_pos = t_ev.position
			_drag_start_screen_pos = t_ev.position
			_drag_start_world_pos = global_position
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
	elif was_tapped and not is_tapped and is_on_battlefield and get_tree() and get_tree().current_scene and get_tree().current_scene.has_method("check_and_queue_triggers"):
		get_tree().current_scene.check_and_queue_triggers("BECOMES_UNTAPPED", self)
	var eb := get_node_or_null("/root/EventBus")
	if eb and eb.has_method("play_sfx"):
		eb.play_sfx("tap")
	if is_on_battlefield and get_tree() and get_tree().current_scene and get_tree().current_scene.has_method("dispatch_card_tap_delta"):
		get_tree().current_scene.dispatch_card_tap_delta(self)
	var target_y_rot := deg_to_rad(-90.0) if is_tapped else 0.0
	if active_tween and active_tween.is_running(): active_tween.kill()
	active_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	active_tween.tween_property(self, "rotation:y", target_y_rot, 0.26)
	if front_face and is_instance_valid(front_face) and is_inside_tree():
		var lift_tw := create_tween()
		lift_tw.tween_property(front_face, "position:y", front_face_rest_pos.y + 0.075, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		lift_tw.tween_property(front_face, "position:y", front_face_rest_pos.y, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

func make_active(data: Dictionary) -> void:
	in_library = false
	class_level = 1
	set_process(true)
	setup(data)
	if collision_shape: collision_shape.disabled = false

func set_sleeve_texture(tex: Texture2D) -> void:
	custom_sleeve_texture = tex
	var back_tex_to_use: Texture2D = custom_sleeve_texture if custom_sleeve_texture != null else get_default_card_back_texture()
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
	if pt_badge_label:
		pt_badge_label.visible = false
		_sync_badge_backdrop(pt_badge_label, 0.24)
	if loyalty_badge_label:
		loyalty_badge_label.visible = false
		_sync_badge_backdrop(loyalty_badge_label, 0.24)
	if status_badge_label:
		status_badge_label.visible = false
		_sync_badge_backdrop(status_badge_label, 0.28)
	if counter_label:
		counter_label.visible = false
	if _flair_root:
		_flair_root.visible = false
		_flair_signature = ""
		for ch in _flair_root.get_children(): ch.queue_free()
		_flair_items.clear()
	if collision_shape: collision_shape.disabled = true
	_update_foil_shader()
	var back_tex_to_use: Texture2D = custom_sleeve_texture if custom_sleeve_texture != null else get_default_card_back_texture()
	if back_tex_to_use and shader_mat:
		shader_mat.set_shader_parameter("front_tex", back_tex_to_use)
		shader_mat.set_shader_parameter("back_tex", back_tex_to_use)

func _on_mouse_entered() -> void:
	if not is_interactive: return
	var _eng_chk := get_tree().current_scene if get_tree() else null
	if _eng_chk and _eng_chk.has_method("is_table_interaction_blocked") and _eng_chk.is_table_interaction_blocked(): return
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
	if (key == "loyalty" or key == "defense") and get_tree() and get_tree().current_scene and get_tree().current_scene.has_method("refresh_playable_card_glows"):
		get_tree().current_scene.call_deferred("refresh_playable_card_glows")
	_refresh_counter_label()

func get_named_counter(counter_type: String) -> int:
	var key := counter_type.strip_edges().to_lower()
	if key == "+1/+1":
		return maxi(0, counter_amount) + int(custom_counters.get("+1/+1", 0))
	if key == "-1/-1":
		return maxi(0, -counter_amount) + int(custom_counters.get("-1/-1", 0))
	return int(custom_counters.get(key, 0))

func _refresh_counter_label() -> void:
	if not counter_label: return
	var lines: Array[String] = []
	if regeneration_shields > 0:
		lines.append("Regen x%d" % regeneration_shields)
	if counter_amount != 0:
		lines.append("%+d/%+d" % [counter_amount, counter_amount])
	for k in custom_counters.keys():
		if str(k) == "loyalty" or str(k) == "defense": continue
		lines.append("%s: %d" % [str(k).capitalize(), int(custom_counters[k])])
	counter_label.text = "\n".join(lines)
	MagicRules.sync_label3d_shadow(counter_label)
	if loyalty_badge_label and is_instance_valid(loyalty_badge_label):
		var has_def: bool = custom_counters.has("defense") or (not card_data.is_empty() and MagicRules.is_battle(card_data, active_face_index) and is_on_battlefield)
		var loy_val: int = int(custom_counters.get("defense", 0)) if has_def else int(custom_counters.get("loyalty", 0))
		if has_def or custom_counters.has("loyalty") or (not card_data.is_empty() and MagicRules.is_planeswalker(card_data, active_face_index) and is_on_battlefield):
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
	counter_amount = 0; plus_counters = 0; marked_damage = 0; has_deathtouch_damage = false; regeneration_shields = 0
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
static var _SHIELD_SHADER: Shader = null
static var _CROSS_SHADER: Shader = null
static var _RAIN_SHADER: Shader = null
static var _SHADOW_HAZE_SHADER: Shader = null
static var _SPEEDLINES_SHADER: Shader = null
static var _FLASH_LIGHTNING_SHADER: Shader = null
static var _MENACE_EYES_SHADER: Shader = null
static var _VIGILANCE_EYE_SHADER: Shader = null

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

func _add_flair_blade(col: Color, offset: float, y: float = 0.21) -> void:
	var root := Node3D.new()
	root.position = Vector3(0.0, y, -0.06)
	root.rotation_degrees = Vector3(-18.0, 0.0, -34.0 if offset == 0.0 else 34.0)
	var blade_mat := StandardMaterial3D.new()
	blade_mat.albedo_color = col
	blade_mat.emission_enabled = true
	blade_mat.emission = col
	blade_mat.emission_energy_multiplier = 0.65
	blade_mat.metallic = 0.90
	blade_mat.roughness = 0.16
	var hilt_mat := StandardMaterial3D.new()
	hilt_mat.albedo_color = Color(0.38, 0.30, 0.16, 1.0)
	hilt_mat.metallic = 0.80
	hilt_mat.roughness = 0.28
	# Tapered blade body
	var blade := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.028, 0.24, 0.008)
	blade.mesh = bm
	blade.position = Vector3(0.0, 0.04, 0.0)
	blade.material_override = blade_mat
	root.add_child(blade)
	# Pointed blade tip
	var tip := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.001
	pm.bottom_radius = 0.016
	pm.height = 0.065
	tip.mesh = pm
	tip.position = Vector3(0.0, 0.19, 0.0)
	tip.material_override = blade_mat
	root.add_child(tip)
	# Crossguard
	var guard := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.105, 0.016, 0.016)
	guard.mesh = gm
	guard.position = Vector3(0.0, -0.085, 0.0)
	guard.material_override = hilt_mat
	root.add_child(guard)
	# Grip
	var grip := MeshInstance3D.new()
	var grm := BoxMesh.new()
	grm.size = Vector3(0.018, 0.065, 0.012)
	grip.mesh = grm
	grip.position = Vector3(0.0, -0.125, 0.0)
	grip.material_override = hilt_mat
	root.add_child(grip)
	_flair_root.add_child(root)
	_flair_items.append({"node": root, "mode": "slash", "speed": 1.6, "offset": offset, "rx": 0.0, "rz": 0.0, "y": y, "amp": 0.0})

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

static func _get_shield_shader() -> Shader:
	if _SHIELD_SHADER == null:
		_SHIELD_SHADER = Shader.new()
		_SHIELD_SHADER.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;
uniform vec4 shield_color : source_color = vec4(0.62, 0.66, 0.72, 0.46);
uniform vec4 rim_color : source_color = vec4(0.84, 0.88, 0.94, 0.82);
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.46)) * 2.0;
	// Heater shield silhouette: flat/curved top, tapering to a point at bottom (UV.y = 1)
	float y_t = clamp((p.y + 0.85) / 1.75, 0.0, 1.0);
	float half_w = mix(0.76, 0.05, pow(y_t, 1.85));
	float top_cap = smoothstep(-0.92, -0.78, p.y);
	float bot_cap = 1.0 - smoothstep(0.84, 0.94, p.y);
	float edge_x = 1.0 - smoothstep(half_w - 0.10, half_w, abs(p.x));
	float fill = edge_x * top_cap * bot_cap;
	float rim_x = smoothstep(half_w - 0.14, half_w - 0.04, abs(p.x)) * (1.0 - smoothstep(half_w - 0.02, half_w + 0.03, abs(p.x)));
	float rim_top = smoothstep(-0.92, -0.84, p.y) * (1.0 - smoothstep(-0.80, -0.72, p.y)) * step(abs(p.x), half_w);
	float rim = max(rim_x * top_cap * bot_cap, rim_top);
	float pulse = 0.88 + 0.12 * sin(TIME * 1.8);
	vec3 col = mix(shield_color.rgb, rim_color.rgb, clamp(rim * 1.4, 0.0, 1.0));
	float a = max(fill * shield_color.a, rim * rim_color.a) * pulse;
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
}"""
	return _SHIELD_SHADER

static func _get_cross_shader() -> Shader:
	if _CROSS_SHADER == null:
		_CROSS_SHADER = Shader.new()
		_CROSS_SHADER.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;
uniform vec4 purple_col : source_color = vec4(0.36, 0.05, 0.56, 0.95);
uniform vec4 green_col : source_color = vec4(0.18, 0.94, 0.34, 0.98);
void fragment() {
	vec2 p = abs(UV - vec2(0.5)) * 2.0;
	// Cross arms
	float v_arm = (1.0 - smoothstep(0.15, 0.22, p.x)) * (1.0 - smoothstep(0.76, 0.86, p.y));
	float h_arm = (1.0 - smoothstep(0.15, 0.22, p.y)) * (1.0 - smoothstep(0.76, 0.86, p.x));
	float outer_cross = max(v_arm, h_arm);
	float v_core = (1.0 - smoothstep(0.06, 0.11, p.x)) * (1.0 - smoothstep(0.66, 0.76, p.y));
	float h_core = (1.0 - smoothstep(0.06, 0.11, p.y)) * (1.0 - smoothstep(0.66, 0.76, p.x));
	float inner_cross = max(v_core, h_core);
	float glow = exp(-length(p) * 2.6) * 0.45;
	float pulse = 0.86 + 0.14 * sin(TIME * 2.6);
	vec3 col = mix(purple_col.rgb * 1.15, green_col.rgb * 1.25, clamp(inner_cross, 0.0, 1.0));
	ALBEDO = col;
	ALPHA = clamp((outer_cross * 0.94 + glow) * pulse, 0.0, 1.0);
}"""
	return _CROSS_SHADER

static func _get_rain_shader() -> Shader:
	if _RAIN_SHADER == null:
		_RAIN_SHADER = Shader.new()
		_RAIN_SHADER.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 rain_color : source_color = vec4(0.48, 0.88, 0.14, 0.90);
void fragment() {
	float cols = 9.0;
	float col_id = floor(UV.x * cols);
	float lx = fract(UV.x * cols) - 0.5;
	float h = fract(sin(col_id * 127.1 + 31.7) * 43758.5453);
	float spd = 1.4 + h * 1.1;
	float y_scroll = fract(UV.y * 2.4 - TIME * spd + h * 4.0);
	float streak = smoothstep(0.18, 0.82, y_scroll) * (1.0 - smoothstep(0.84, 0.98, y_scroll));
	float width = 1.0 - smoothstep(0.08, 0.24, abs(lx));
	float v_fade = smoothstep(0.0, 0.22, UV.y) * (1.0 - smoothstep(0.75, 1.0, UV.y));
	float h_fade = smoothstep(0.0, 0.15, UV.x) * (1.0 - smoothstep(0.85, 1.0, UV.x));
	float a = streak * width * v_fade * h_fade * rain_color.a;
	ALBEDO = rain_color.rgb * 1.35;
	ALPHA = clamp(a, 0.0, 1.0);
}"""
	return _RAIN_SHADER

static func _get_shadow_haze_shader() -> Shader:
	if _SHADOW_HAZE_SHADER == null:
		_SHADOW_HAZE_SHADER = Shader.new()
		_SHADOW_HAZE_SHADER.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;
void fragment() {
	vec2 p = abs(UV - vec2(0.5)) * 2.0;
	float box_d = max(p.x, p.y);
	float outer_fade = 1.0 - smoothstep(0.74, 1.0, box_d);
	float inner_fade = smoothstep(0.48, 0.82, box_d);
	float ang = atan(UV.y - 0.5, UV.x - 0.5);
	float wisp = 0.68 + 0.32 * sin(ang * 5.0 + TIME * 1.7) * cos(ang * 3.0 - TIME * 1.2);
	float breathe = 0.82 + 0.18 * sin(TIME * 1.4);
	ALBEDO = vec3(0.02, 0.02, 0.04);
	ALPHA = clamp(outer_fade * inner_fade * wisp * breathe * 0.82, 0.0, 1.0);
}"""
	return _SHADOW_HAZE_SHADER

func _add_defender_wall() -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.46, 0.36)
	mi.mesh = qm
	mi.position = Vector3(0.0, 0.12, -0.47)
	mi.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = _get_shield_shader()
	mi.material_override = mat
	_flair_root.add_child(mi)
	_flair_items.append({"node": mi, "mode": "pulse", "speed": 1.4, "offset": 0.0, "rx": 0.0, "rz": 0.0, "y": 0.12, "amp": 0.03})

func _add_lifelink_halo() -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.14
	tm.outer_radius = 0.175
	tm.rings = 24
	tm.ring_segments = 12
	mi.mesh = tm
	mi.position = Vector3(0.0, 0.22, -0.10)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.86, 0.28, 0.96)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.80, 0.20)
	mat.emission_energy_multiplier = 0.95
	mat.metallic = 0.70
	mat.roughness = 0.18
	mi.material_override = mat
	_flair_root.add_child(mi)
	_flair_items.append({"node": mi, "mode": "spin", "speed": 1.1, "offset": 0.0, "rx": 0.0, "rz": 0.0, "y": 0.22, "amp": 0.0})

func _add_deathtouch_horns() -> void:
	var horn_mat := StandardMaterial3D.new()
	horn_mat.albedo_color = Color(0.28, 0.04, 0.48, 1.0)
	horn_mat.emission_enabled = true
	horn_mat.emission = Color(0.36, 0.06, 0.62)
	horn_mat.emission_energy_multiplier = 0.65
	horn_mat.metallic = 0.35
	horn_mat.roughness = 0.30
	for side in [-1.0, 1.0]:
		var h_root := Node3D.new()
		h_root.position = Vector3(side * 0.16, 0.05, -0.34)
		h_root.rotation_degrees = Vector3(12.0, 0.0, -side * 16.0)
		# Lower horn segment
		var base_seg := MeshInstance3D.new()
		var cm1 := CylinderMesh.new()
		cm1.top_radius = 0.022
		cm1.bottom_radius = 0.036
		cm1.height = 0.12
		base_seg.mesh = cm1
		base_seg.position = Vector3(0.0, 0.06, 0.0)
		base_seg.material_override = horn_mat
		h_root.add_child(base_seg)
		# Curved upper tip curving inward & forward
		var tip_seg := MeshInstance3D.new()
		var cm2 := CylinderMesh.new()
		cm2.top_radius = 0.002
		cm2.bottom_radius = 0.022
		cm2.height = 0.13
		tip_seg.mesh = cm2
		tip_seg.position = Vector3(-side * 0.022, 0.165, -0.015)
		tip_seg.rotation_degrees = Vector3(-14.0, 0.0, side * 24.0)
		tip_seg.material_override = horn_mat
		h_root.add_child(tip_seg)
		_flair_root.add_child(h_root)

func _add_toxic_rain() -> void:
	for ang_y in [-25.0, 25.0]:
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.56, 0.30)
		mi.mesh = qm
		mi.position = Vector3(0.0, 0.21, 0.0)
		mi.rotation_degrees = Vector3(-15.0, ang_y, 0.0)
		var mat := ShaderMaterial.new()
		mat.shader = _get_rain_shader()
		mi.material_override = mat
		_flair_root.add_child(mi)

static func _get_speedlines_shader() -> Shader:
	if _SPEEDLINES_SHADER == null:
		_SPEEDLINES_SHADER = Shader.new()
		_SPEEDLINES_SHADER.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 line_color : source_color = vec4(1.0, 0.16, 0.12, 0.92);
void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float sector = floor(ang * 14.0);
	float h = fract(sin(sector * 91.7 + 17.3) * 43758.5453);
	float ray = pow(max(0.0, sin(ang * 28.0 + h * 6.283)), 6.0);
	float streak = fract(r * 2.2 - TIME * (3.6 + h * 2.4) + h * 3.0);
	float dash = smoothstep(0.15, 0.55, streak) * (1.0 - smoothstep(0.75, 0.98, streak));
	float outer_mask = smoothstep(0.45, 0.72, r) * (1.0 - smoothstep(0.86, 1.08, r));
	float a = ray * (0.45 + 0.55 * dash) * outer_mask * line_color.a;
	ALBEDO = mix(line_color.rgb, vec3(1.0, 0.55, 0.25), dash * 0.45) * 1.35;
	ALPHA = clamp(a, 0.0, 1.0);
}"""
	return _SPEEDLINES_SHADER

func _add_silver_sword() -> void:
	var root := Node3D.new()
	root.position = Vector3(0.0, 0.22, -0.04)
	root.rotation_degrees = Vector3(-16.0, 0.0, -32.0)
	var silver := StandardMaterial3D.new()
	silver.albedo_color = Color(0.88, 0.92, 0.98, 1.0)
	silver.emission_enabled = true
	silver.emission = Color(0.70, 0.80, 0.95)
	silver.emission_energy_multiplier = 0.55
	silver.metallic = 0.92
	silver.roughness = 0.16
	var hilt_mat := StandardMaterial3D.new()
	hilt_mat.albedo_color = Color(0.42, 0.46, 0.54, 1.0)
	hilt_mat.metallic = 0.85
	hilt_mat.roughness = 0.28
	# Blade
	var blade := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.032, 0.30, 0.010)
	blade.mesh = bm
	blade.position = Vector3(0.0, 0.06, 0.0)
	blade.material_override = silver
	root.add_child(blade)
	# Crossguard
	var guard := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.11, 0.018, 0.018)
	guard.mesh = gm
	guard.position = Vector3(0.0, -0.09, 0.0)
	guard.material_override = hilt_mat
	root.add_child(guard)
	# Grip + pommel
	var grip := MeshInstance3D.new()
	var grm := BoxMesh.new()
	grm.size = Vector3(0.020, 0.075, 0.014)
	grip.mesh = grm
	grip.position = Vector3(0.0, -0.135, 0.0)
	grip.material_override = hilt_mat
	root.add_child(grip)
	_flair_root.add_child(root)
	_flair_items.append({"node": root, "mode": "spin", "speed": 1.0, "offset": 0.0, "rx": 0.0, "rz": 0.0, "y": 0.22, "amp": 0.0})

func _add_red_crown() -> void:
	var root := Node3D.new()
	root.position = Vector3(0.0, 0.23, -0.08)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.14, 0.16, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.92, 0.10, 0.14)
	mat.emission_energy_multiplier = 0.85
	mat.metallic = 0.65
	mat.roughness = 0.22
	# Crown base ring
	var band := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.085
	tm.outer_radius = 0.108
	tm.rings = 20
	tm.ring_segments = 8
	band.mesh = tm
	band.material_override = mat
	root.add_child(band)
	# 5 crown points
	for i in range(5):
		var ang := float(i) * TAU / 5.0
		var spike := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.002
		pm.bottom_radius = 0.020
		pm.height = 0.065
		spike.mesh = pm
		spike.position = Vector3(cos(ang) * 0.095, 0.036, sin(ang) * 0.095)
		spike.material_override = mat
		root.add_child(spike)
	_flair_root.add_child(root)
	_flair_items.append({"node": root, "mode": "spin", "speed": 1.2, "offset": 0.0, "rx": 0.0, "rz": 0.0, "y": 0.23, "amp": 0.0})

func _add_haste_speedlines() -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.92, 1.20)
	mi.mesh = qm
	mi.position = Vector3(0.0, 0.008, 0.0)
	mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = _get_speedlines_shader()
	mi.material_override = mat
	_flair_root.add_child(mi)

static func _get_flash_lightning_shader() -> Shader:
	if _FLASH_LIGHTNING_SHADER == null:
		_FLASH_LIGHTNING_SHADER = Shader.new()
		_FLASH_LIGHTNING_SHADER.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 bolt_color : source_color = vec4(0.42, 0.90, 1.0, 0.78);
void fragment() {
	vec2 uv = UV;
	float t = floor(TIME * 7.0);
	float burst = step(0.52, fract(sin(t * 43.17) * 43758.5453));
	float seed = fract(sin(t * 19.31 + 5.7) * 19283.41);
	// Primary diagonal bolt across card
	float jag1 = sin(uv.y * 22.0 + seed * 18.0) * 0.06 + sin(uv.y * 47.0 - t * 3.1) * 0.025;
	float d1 = abs((uv.x - (0.25 + 0.50 * uv.y + jag1)) - (seed - 0.5) * 0.25);
	float b1 = exp(-d1 * 55.0) * 0.95;
	// Secondary cross-arc
	float jag2 = sin(uv.x * 26.0 - seed * 14.0) * 0.05 + cos(uv.x * 53.0 + t * 2.7) * 0.02;
	float d2 = abs((uv.y - (0.68 - 0.35 * uv.x + jag2)) + (seed - 0.5) * 0.20);
	float b2 = exp(-d2 * 60.0) * 0.65;
	float edge_fade = smoothstep(0.0, 0.08, uv.x) * (1.0 - smoothstep(0.92, 1.0, uv.x)) * smoothstep(0.0, 0.08, uv.y) * (1.0 - smoothstep(0.92, 1.0, uv.y));
	float intensity = (b1 + b2) * edge_fade * (0.22 + 0.78 * burst);
	ALBEDO = mix(bolt_color.rgb, vec3(0.95, 0.98, 1.0), clamp(intensity, 0.0, 1.0)) * 1.25;
	ALPHA = clamp(intensity * bolt_color.a, 0.0, 1.0);
}"""
	return _FLASH_LIGHTNING_SHADER

static func _get_menace_eyes_shader() -> Shader:
	if _MENACE_EYES_SHADER == null:
		_MENACE_EYES_SHADER = Shader.new()
		_MENACE_EYES_SHADER.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 eye_color : source_color = vec4(1.0, 0.14, 0.10, 0.96);
void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	// Mirror X to draw twin slanted menacing eyes
	vec2 ep = vec2(abs(p.x) - 0.36, p.y);
	// Slant inward toward center
	float ang = -0.36;
	vec2 rot_p = vec2(ep.x * cos(ang) - ep.y * sin(ang), ep.x * sin(ang) + ep.y * cos(ang));
	float eye_shape = length(vec2(rot_p.x / 0.24, rot_p.y / 0.095));
	float core = 1.0 - smoothstep(0.55, 0.95, eye_shape);
	float glow = exp(-eye_shape * eye_shape * 1.8) * 0.65;
	float slit = 1.0 - smoothstep(0.04, 0.09, abs(rot_p.x)) * (1.0 - step(0.18, abs(rot_p.y)));
	float pulse = 0.80 + 0.20 * sin(TIME * 2.8);
	vec3 col = mix(eye_color.rgb, vec3(1.0, 0.55, 0.20), core * 0.6);
	ALBEDO = col * (1.3 - slit * 0.35);
	ALPHA = clamp((core + glow) * pulse * eye_color.a, 0.0, 1.0);
}"""
	return _MENACE_EYES_SHADER

static func _get_vigilance_eye_shader() -> Shader:
	if _VIGILANCE_EYE_SHADER == null:
		_VIGILANCE_EYE_SHADER = Shader.new()
		_VIGILANCE_EYE_SHADER.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec4 silver_col : source_color = vec4(0.86, 0.92, 1.0, 0.95);
uniform vec4 gold_col : source_color = vec4(1.0, 0.88, 0.42, 0.95);
void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	// Almond eye outline
	float top_arc = 0.42 * (1.0 - p.x * p.x * 1.35);
	float in_eye = step(abs(p.x), 0.86) * smoothstep(top_arc + 0.06, top_arc - 0.02, abs(p.y));
	float rim = step(abs(p.x), 0.88) * exp(-abs(abs(p.y) - max(0.0, top_arc)) * 16.0);
	// Iris & pupil
	float r = length(p);
	float iris = exp(-abs(r - 0.22) * 14.0) * in_eye;
	float pupil = (1.0 - smoothstep(0.07, 0.12, r)) * in_eye;
	float gleam = exp(-length(p - vec2(-0.08, -0.07)) * 24.0) * in_eye;
	float pulse = 0.86 + 0.14 * sin(TIME * 1.9);
	vec3 col = mix(silver_col.rgb, gold_col.rgb, clamp(iris + gleam, 0.0, 1.0));
	float a = max(rim * 0.92, max(iris * 0.95, max(pupil * 0.70, gleam))) * pulse;
	ALBEDO = col * 1.25;
	ALPHA = clamp(a * silver_col.a, 0.0, 1.0);
}"""
	return _VIGILANCE_EYE_SHADER

func _add_vigilance_eye() -> void:
	var root := Node3D.new()
	root.position = Vector3(0.0, 0.22, -0.06)
	var sclera_mat := StandardMaterial3D.new()
	sclera_mat.albedo_color = Color(0.96, 0.97, 1.0, 1.0)
	sclera_mat.emission_enabled = true
	sclera_mat.emission = Color(0.75, 0.82, 0.95)
	sclera_mat.emission_energy_multiplier = 0.25
	sclera_mat.roughness = 0.18
	var iris_mat := StandardMaterial3D.new()
	iris_mat.albedo_color = Color(0.96, 0.78, 0.24, 1.0)
	iris_mat.emission_enabled = true
	iris_mat.emission = Color(1.0, 0.82, 0.30)
	iris_mat.emission_energy_multiplier = 0.65
	iris_mat.metallic = 0.35
	iris_mat.roughness = 0.15
	var pupil_mat := StandardMaterial3D.new()
	pupil_mat.albedo_color = Color(0.03, 0.03, 0.05, 1.0)
	pupil_mat.roughness = 0.10
	# Eyeball
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.068
	sm.height = 0.136
	ball.mesh = sm
	ball.scale = Vector3(1.12, 0.92, 0.95)
	ball.material_override = sclera_mat
	root.add_child(ball)
	# Iris (facing forward/up toward camera)
	var iris := MeshInstance3D.new()
	var im := SphereMesh.new()
	im.radius = 0.038
	im.height = 0.076
	iris.mesh = im
	iris.scale = Vector3(1.0, 1.0, 0.35)
	iris.position = Vector3(0.0, 0.015, 0.056)
	iris.material_override = iris_mat
	root.add_child(iris)
	# Pupil
	var pupil := MeshInstance3D.new()
	var pm := SphereMesh.new()
	pm.radius = 0.018
	pm.height = 0.036
	pupil.mesh = pm
	pupil.scale = Vector3(1.0, 1.0, 0.35)
	pupil.position = Vector3(0.0, 0.018, 0.068)
	pupil.material_override = pupil_mat
	root.add_child(pupil)
	_flair_root.add_child(root)
	_flair_items.append({"node": root, "mode": "spin", "speed": 0.9, "offset": 0.0, "rx": 0.0, "rz": 0.0, "y": 0.22, "amp": 0.0})

func _add_menace_eyes() -> void:
	var root := Node3D.new()
	root.position = Vector3(0.0, 0.20, -0.22)
	var sclera_mat := StandardMaterial3D.new()
	sclera_mat.albedo_color = Color(0.95, 0.78, 0.78, 1.0)
	sclera_mat.emission_enabled = true
	sclera_mat.emission = Color(0.55, 0.08, 0.08)
	sclera_mat.emission_energy_multiplier = 0.35
	sclera_mat.roughness = 0.22
	var iris_mat := StandardMaterial3D.new()
	iris_mat.albedo_color = Color(1.0, 0.16, 0.10, 1.0)
	iris_mat.emission_enabled = true
	iris_mat.emission = Color(1.0, 0.14, 0.08)
	iris_mat.emission_energy_multiplier = 0.95
	iris_mat.roughness = 0.15
	var pupil_mat := StandardMaterial3D.new()
	pupil_mat.albedo_color = Color(0.02, 0.01, 0.02, 1.0)
	var brow_mat := StandardMaterial3D.new()
	brow_mat.albedo_color = Color(0.18, 0.02, 0.03, 1.0)
	brow_mat.roughness = 0.45
	for side in [-1.0, 1.0]:
		var eye := Node3D.new()
		eye.position = Vector3(side * 0.095, 0.0, 0.0)
		# Eyeball
		var ball := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.048
		sm.height = 0.096
		ball.mesh = sm
		ball.scale = Vector3(1.15, 0.88, 0.92)
		ball.material_override = sclera_mat
		eye.add_child(ball)
		# Crimson Iris
		var iris := MeshInstance3D.new()
		var im := SphereMesh.new()
		im.radius = 0.029
		im.height = 0.058
		iris.mesh = im
		iris.scale = Vector3(1.0, 1.0, 0.35)
		iris.position = Vector3(0.0, 0.008, 0.040)
		iris.material_override = iris_mat
		eye.add_child(iris)
		# Vertical slit pupil
		var slit := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.010, 0.042, 0.014)
		slit.mesh = bm
		slit.position = Vector3(0.0, 0.008, 0.048)
		slit.material_override = pupil_mat
		eye.add_child(slit)
		# Scowling brow
		var brow := MeshInstance3D.new()
		var brm := BoxMesh.new()
		brm.size = Vector3(0.11, 0.018, 0.035)
		brow.mesh = brm
		brow.position = Vector3(0.0, 0.038, 0.026)
		brow.rotation_degrees = Vector3(0.0, 0.0, -side * 22.0)
		brow.material_override = brow_mat
		eye.add_child(brow)
		root.add_child(eye)
	_flair_root.add_child(root)
	_flair_items.append({"node": root, "mode": "pulse", "speed": 2.0, "offset": 0.0, "rx": 0.0, "rz": 0.0, "y": 0.20, "amp": 0.06})

func _add_reach_bow() -> void:
	var root := Node3D.new()
	root.position = Vector3(0.0, 0.22, -0.04)
	root.rotation_degrees = Vector3(-16.0, 0.0, -25.0)
	var bow_mat := StandardMaterial3D.new()
	bow_mat.albedo_color = Color(0.24, 0.78, 0.44, 1.0)
	bow_mat.emission_enabled = true
	bow_mat.emission = Color(0.18, 0.72, 0.38)
	bow_mat.emission_energy_multiplier = 0.55
	bow_mat.metallic = 0.55
	bow_mat.roughness = 0.28
	var str_mat := StandardMaterial3D.new()
	str_mat.albedo_color = Color(0.88, 0.96, 0.92, 0.95)
	str_mat.emission_enabled = true
	str_mat.emission = Color(0.75, 0.95, 0.85)
	str_mat.emission_energy_multiplier = 0.45
	# Curved bow stave (5 angled segments forming a D-arc)
	for i in range(5):
		var t := float(i - 2) / 2.0
		var seg := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.016, 0.072, 0.014)
		seg.mesh = bm
		seg.position = Vector3(-t * t * 0.045 + 0.03, t * 0.125, 0.0)
		seg.rotation_degrees = Vector3(0.0, 0.0, t * 28.0)
		seg.material_override = bow_mat
		root.add_child(seg)
	# Bowstring
	var bstr := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.005, 0.30, 0.005)
	bstr.mesh = sm
	bstr.position = Vector3(-0.045, 0.0, 0.0)
	bstr.material_override = str_mat
	root.add_child(bstr)
	# Nocked arrow pointing forward/up
	var shaft := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.28, 0.010, 0.010)
	shaft.mesh = am
	shaft.position = Vector3(0.04, 0.0, 0.0)
	shaft.material_override = str_mat
	root.add_child(shaft)
	var head := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.001
	hm.bottom_radius = 0.018
	hm.height = 0.045
	head.mesh = hm
	head.position = Vector3(0.19, 0.0, 0.0)
	head.rotation_degrees = Vector3(0.0, 0.0, -90.0)
	head.material_override = bow_mat
	root.add_child(head)
	_flair_root.add_child(root)
	_flair_items.append({"node": root, "mode": "spin", "speed": 1.05, "offset": 0.0, "rx": 0.0, "rz": 0.0, "y": 0.22, "amp": 0.0})

func _add_flash_lightning() -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.64, 0.89)
	mi.mesh = qm
	mi.position = Vector3(0.0, 0.024, 0.0)
	mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = _get_flash_lightning_shader()
	mi.material_override = mat
	_flair_root.add_child(mi)

func _add_shadow_haze() -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.84, 1.12)
	mi.mesh = qm
	mi.position = Vector3(0.0, 0.006, 0.0)
	mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = _get_shadow_haze_shader()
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
	for kw in ["flying", "first strike", "double strike", "deathtouch", "trample", "vigilance", "lifelink", "haste", "reach", "indestructible", "hexproof", "shroud", "ward", "menace", "flash", "defender", "infect", "wither", "toxic", "poisonous", "shadow"]:
		if has_keyword(kw):
			kws.append(kw)
	if not ("toxic" in kws):
		for pk in parsed_abilities.get("keywords", []) + layer_granted_keywords:
			var pk_l := str(pk).to_lower()
			if pk_l.begins_with("toxic") or pk_l.begins_with("poisonous"):
				kws.append("toxic")
				break
	var is_creat := MagicRules.is_creature(card_data, active_face_index, self)
	var is_sick := is_on_battlefield and is_creat and has_summoning_sickness and not has_keyword("haste")
	var low_ol_f := get_active_oracle_text().to_lower() if is_on_battlefield else ""
	var is_goaded := is_on_battlefield and (goaded_by_player_id > 0 or (is_creat and ("attacks each combat if able" in low_ol_f or "attacks each turn if able" in low_ol_f)) or (has_meta("must_attack") and bool(get_meta("must_attack"))))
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
		_add_vigilance_eye()
	if "defender" in kws:
		_add_defender_wall()
	# Flying uses floating/bobbing animation in _process only (no underglow)
	if "trample" in kws:
		_add_trample_cracks(Color(0.80, 0.32, 0.10, 0.90))

	if "haste" in kws:
		_add_haste_speedlines()
	if "deathtouch" in kws:
		_add_deathtouch_horns()
	if "lifelink" in kws:
		_add_lifelink_halo()
	if "infect" in kws or "wither" in kws or "toxic" in kws or "poisonous" in kws:
		_add_toxic_rain()
	if "shadow" in kws:
		_add_shadow_haze()
	if "double strike" in kws:
		_add_flair_blade(Color(1.0, 0.85, 0.25, 0.98), 0.0, 0.20)
		_add_flair_blade(Color(1.0, 0.96, 0.70, 0.98), PI, 0.25)
	elif "first strike" in kws:
		_add_flair_blade(Color(1.0, 0.84, 0.28, 0.96), 0.0, 0.21)
	if "menace" in kws:
		_add_menace_eyes()
	if "reach" in kws:
		_add_reach_bow()
	if "flash" in kws:
		_add_flash_lightning()

	# Creature Status Animations
	if is_sick:
		_add_flair_mote(Color(0.68, 0.70, 0.75, 0.78), 0.040, "orbit", 0.65, 0.0, 0.24, 0.34, 0.085)
		_add_flair_mote(Color(0.52, 0.55, 0.60, 0.68), 0.032, "orbit", 0.65, PI, 0.24, 0.34, 0.115)
	if is_goaded:
		_add_red_crown()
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
