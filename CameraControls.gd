class_name CameraControls
extends Camera3D

@export_category("Movement Settings")
@export var move_speed: float = 12.0
@export var fast_multiplier: float = 2.5
@export var mouse_sensitivity: float = 0.003

@export_category("Zoom Settings")
@export var zoom_speed: float = 1.2
@export var zoom_smoothness: float = 10.0
@export var min_zoom: float = 3.0
@export var max_zoom: float = 9.6
@export var room_bounds_xz: float = 17.5
@export var room_min_y: float = 1.2
@export var room_max_y: float = 9.6
@export var stick_deadzone: float = 0.18
@export var trigger_zoom_speed: float = 12.0
@export var stick_look_speed: float = 1.8

@export_category("Home Settings")
@export var home_position: Vector3 = Vector3(0.0, 3.35, 8.30)
@export var home_pitch_degrees: float = -33.5
@export var home_rotation: Vector3 = Vector3(deg_to_rad(-33.5), 0.0, 0.0)

@onready var target_y: float = home_position.y

var is_rotating: bool = false
var is_resetting: bool = false
var active_tween: Tween = null
var _touches: Dictionary = {}
var _touch_on_hand_card: bool = false
@export var touch_pan_speed: float = 0.012
@export var touch_zoom_speed: float = 0.022
@export var touch_rotate_speed: float = 0.004

func _ready() -> void:
	var hand_light := SpotLight3D.new()
	hand_light.name = "HandOnlyCameraLight"
	hand_light.light_color = Color(1.0, 0.98, 0.95, 1.0)
	hand_light.light_energy = 1.65
	hand_light.spot_range = 12.0
	hand_light.spot_angle = 58.0
	hand_light.light_cull_mask = 2
	hand_light.shadow_enabled = false
	add_child(hand_light)
	home_rotation.x = deg_to_rad(home_pitch_degrees)
	position = home_position
	rotation = home_rotation
	target_y = home_position.y

func _unhandled_input(event: InputEvent) -> void:
	var parent_modal: bool = get_parent() != null and get_parent().has_method("is_modal_ui_open") and bool(get_parent().is_modal_ui_open())
	if parent_modal and is_rotating:
		is_rotating = false
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if event is InputEventScreenTouch:
		var t_ev := event as InputEventScreenTouch
		if t_ev.pressed:
			_touches[t_ev.index] = t_ev.position
			if _touches.size() == 1:
				_touch_on_hand_card = false
				var space := get_world_3d().direct_space_state
				if space:
					var ro := project_ray_origin(t_ev.position)
					var rd := project_ray_normal(t_ev.position)
					var q := PhysicsRayQueryParameters3D.create(ro, ro + rd * 50.0)
					q.collide_with_areas = true
					q.collide_with_bodies = true
					var hit := space.intersect_ray(q)
					if hit and hit.has("collider"):
						var col = hit["collider"]
						if col != null and ("is_interactive" in col) and bool(col.get("is_interactive")) and not bool(col.get("is_on_battlefield")):
							_touch_on_hand_card = true
		else:
			_touches.erase(t_ev.index)
			if _touches.is_empty(): _touch_on_hand_card = false
		return
	elif event is InputEventScreenDrag:
		var d_ev := event as InputEventScreenDrag
		var prev_pos: Vector2 = _touches.get(d_ev.index, d_ev.position - d_ev.relative)
		_touches[d_ev.index] = d_ev.position
		if parent_modal: return
		if _touches.size() == 1:
			if _touch_on_hand_card: return
			var fwd := -global_transform.basis.z
			fwd.y = 0.0
			if fwd.length_squared() < 0.0001:
				fwd = Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, rotation.y)
			fwd = fwd.normalized()
			var right := global_transform.basis.x
			right.y = 0.0
			if right.length_squared() < 0.0001:
				right = Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, rotation.y)
			right = right.normalized()
			global_position += right * (-d_ev.relative.x * touch_pan_speed) + fwd * (d_ev.relative.y * touch_pan_speed)
			_clamp_to_room_bounds()
			get_viewport().set_input_as_handled()
		elif _touches.size() == 2:
			var keys: Array = _touches.keys()
			var other_idx: int = keys[1] if keys[0] == event.index else keys[0]
			var other_pos: Vector2 = _touches[other_idx]
			var old_dist: float = prev_pos.distance_to(other_pos)
			var new_dist: float = (event as InputEventScreenDrag).position.distance_to(other_pos)
			var dist_delta: float = new_dist - old_dist
			target_y = clampf(target_y - dist_delta * touch_zoom_speed, min_zoom, max_zoom)
			rotate_y(-event.relative.x * touch_rotate_speed * 0.5)
			rotate_object_local(Vector3.RIGHT, -event.relative.y * touch_rotate_speed * 0.5)
			rotation.x = clampf(rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))
			get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton:
		var gui_hovered: bool = get_viewport().gui_get_hovered_control() != null
		if parent_modal or gui_hovered:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			is_rotating = event.pressed
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if is_rotating else Input.MOUSE_MODE_VISIBLE)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_y = clampf(target_y - zoom_speed, min_zoom, max_zoom)
			get_viewport().set_input_as_handled()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_y = clampf(target_y + zoom_speed, min_zoom, max_zoom)
			get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion and is_rotating:
		rotate_y(-event.relative.x * mouse_sensitivity)
		rotate_object_local(Vector3.RIGHT, -event.relative.y * mouse_sensitivity)
		rotation.x = clampf(rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))

	elif event is InputEventKey and event.pressed and event.keycode == (get_parent().get_keybind("reset_camera") if (get_parent() != null and get_parent().has_method("get_keybind")) else KEY_HOME):
		if not parent_modal:
			reset_to_home()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_RIGHT_STICK:
		if not parent_modal:
			reset_to_home()
			get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if is_resetting:
		return
	# Smooth zoom target lerp
	if not is_equal_approx(position.y, target_y):
		position.y = lerpf(position.y, target_y, zoom_smoothness * delta)

	var parent_modal: bool = get_parent() != null and get_parent().has_method("is_modal_ui_open") and bool(get_parent().is_modal_ui_open())
	if parent_modal:
		if is_rotating:
			is_rotating = false
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return

	var input_dir := Vector3.ZERO
	if Input.is_key_pressed(KEY_UP): input_dir.y += 1.0
	if Input.is_key_pressed(KEY_DOWN): input_dir.y -= 1.0
	if Input.is_key_pressed(KEY_LEFT): input_dir.x -= 1.0
	if Input.is_key_pressed(KEY_RIGHT): input_dir.x += 1.0
	if not parent_modal and not Input.get_connected_joypads().is_empty():
		var rx: float = Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
		var ry: float = Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
		var r_vec := Vector2(rx, ry)
		var lt: float = Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
		var rt: float = Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT)
		if rt > 0.1:
			if r_vec.length() > stick_deadzone:
				rotate_y(-r_vec.x * stick_look_speed * delta)
				rotate_object_local(Vector3.RIGHT, -r_vec.y * stick_look_speed * delta)
				rotation.x = clampf(rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))
		elif lt > 0.1:
			if absf(ry) > stick_deadzone:
				target_y = clampf(target_y + ry * trigger_zoom_speed * delta, min_zoom, max_zoom)
		elif r_vec.length() > stick_deadzone:
			input_dir.x += r_vec.x
			input_dir.y -= r_vec.y

	if input_dir != Vector3.ZERO:
		var current_speed := move_speed * (fast_multiplier if Input.is_key_pressed(KEY_SHIFT) else 1.0)
		var fwd := -global_transform.basis.z
		fwd.y = 0.0
		if fwd.length_squared() < 0.0001:
			fwd = Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, rotation.y)
		fwd = fwd.normalized()
		var right := global_transform.basis.x
		right.y = 0.0
		if right.length_squared() < 0.0001:
			right = Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, rotation.y)
		right = right.normalized()
		var move_vec := (right * input_dir.x + fwd * input_dir.y)
		if move_vec.length_squared() > 0.0001:
			global_position += move_vec.normalized() * current_speed * delta
	_clamp_to_room_bounds()

func reset_to_home() -> void:
	target_y = home_position.y
	is_resetting = true
	if active_tween and active_tween.is_running():
		active_tween.kill()

	home_rotation.x = deg_to_rad(home_pitch_degrees)
	var target_quat := Quaternion.from_euler(home_rotation)
	active_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	active_tween.tween_property(self, "position", home_position, 0.45)
	active_tween.tween_property(self, "quaternion", target_quat, 0.45)
	active_tween.chain().tween_callback(func():
		is_resetting = false
		rotation = home_rotation
		target_y = home_position.y
	)

func _clamp_to_room_bounds() -> void:
	position.x = clampf(position.x, -room_bounds_xz, room_bounds_xz)
	position.z = clampf(position.z, -room_bounds_xz, room_bounds_xz)
	position.y = clampf(position.y, room_min_y, room_max_y)
	target_y = clampf(target_y, room_min_y, room_max_y)
