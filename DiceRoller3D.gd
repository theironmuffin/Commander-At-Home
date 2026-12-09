class_name DiceRoller3D
extends RefCounted

static func _get_eb(engine: Node) -> Node:
	return engine.get_node_or_null("/root/EventBus") if (engine and engine.is_inside_tree()) else null


static func create_d20_die_node() -> Dictionary:
	var root := Node3D.new()
	var spin_node := Node3D.new()
	spin_node.name = "SpinPivot"
	root.add_child(spin_node)
	var align_node := Node3D.new()
	align_node.name = "AlignPivot"
	spin_node.add_child(align_node)

	var phi: float = (1.0 + sqrt(5.0)) * 0.5
	var radius: float = 0.24
	var raw_verts: Array[Vector3] = [
		Vector3(-1, phi, 0), Vector3(1, phi, 0), Vector3(-1, -phi, 0), Vector3(1, -phi, 0),
		Vector3(0, -1, phi), Vector3(0, 1, phi), Vector3(0, -1, -phi), Vector3(0, 1, -phi),
		Vector3(phi, 0, -1), Vector3(phi, 0, 1), Vector3(-phi, 0, -1), Vector3(-phi, 0, 1)
	]
	var verts: Array[Vector3] = []
	for v in raw_verts:
		verts.append(v.normalized() * radius)

	var faces: Array = [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
		[1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]
	]

	var die_palette: Array[Color] = [
		Color(0.08, 0.14, 0.27, 1.0), # Midnight Blue (dark)
		Color(0.48, 0.07, 0.10, 1.0), # Crimson Velvet (dark)
		Color(0.06, 0.24, 0.14, 1.0), # Emerald Grove (dark)
		Color(0.24, 0.09, 0.34, 1.0), # Royal Amethyst (dark)
		Color(0.09, 0.09, 0.11, 1.0), # Obsidian Black (dark)
		Color(0.92, 0.89, 0.82, 1.0), # Ivory Pearl (light)
		Color(0.68, 0.85, 0.96, 1.0), # Glacier Sky (light)
		Color(0.66, 0.90, 0.74, 1.0), # Mint Jade (light)
		Color(0.95, 0.78, 0.36, 1.0), # Sunburst Gold (light)
		Color(0.94, 0.70, 0.74, 1.0), # Rose Quartz (light)
	]
	var die_color: Color = die_palette[randi() % die_palette.size()]
	var lum: float = die_color.r * 0.299 + die_color.g * 0.587 + die_color.b * 0.114
	var is_dark: bool = lum < 0.52
	var num_color: Color = Color(0.96, 0.96, 0.98, 0.96) if is_dark else Color(0.06, 0.06, 0.08, 0.96)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face_normals: Dictionary = {}

	for f_idx in range(faces.size()):
		var f: Array = faces[f_idx]
		var a: Vector3 = verts[int(f[0])]
		var b: Vector3 = verts[int(f[1])]
		var c: Vector3 = verts[int(f[2])]
		var center: Vector3 = (a + b + c) / 3.0
		var n: Vector3 = (b - a).cross(c - a).normalized()
		if n.dot(center) < 0.0:
			var tmp := b; b = c; c = tmp
			n = -n
		# Godot front-face winding is clockwise when viewed from outside (opposite n)
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(c)
		st.set_normal(n); st.add_vertex(b)

		var face_num: int = f_idx + 1
		face_normals[face_num] = n

		var lbl := Label3D.new()
		lbl.text = str(face_num)
		lbl.modulate = num_color
		lbl.outline_size = 0
		lbl.font_size = 24
		lbl.pixel_size = 0.0044
		lbl.double_sided = false
		var up_tan: Vector3 = (a - center).normalized()
		var right_tan: Vector3 = up_tan.cross(n).normalized()
		up_tan = n.cross(right_tan).normalized()
		lbl.basis = Basis(right_tan, up_tan, n)
		lbl.position = center + n * 0.004
		align_node.add_child(lbl)
		if is_dark:
			MagicRules.apply_label3d_shadow(lbl, Vector3(0.004, -0.005, -0.001), 0.65)

	var body_mi := MeshInstance3D.new()
	body_mi.mesh = st.commit()
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = die_color
	body_mat.metallic = 0.08
	body_mat.roughness = 0.16
	body_mat.clearcoat = 0.65
	body_mat.clearcoat_roughness = 0.12
	body_mi.set_surface_override_material(0, body_mat)
	align_node.add_child(body_mi)

	return {"node": root, "spin": spin_node, "align": align_node, "normals": face_normals, "verts": verts}

static func create_dice_table_floor(engine: Node) -> StaticBody3D:
	var floor_body := StaticBody3D.new()
	floor_body.name = "DiceTableFloor"
	floor_body.collision_layer = 8
	floor_body.collision_mask = 8
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(24.0, 0.4, 24.0)
	col.shape = box
	col.position = Vector3(0.0, -0.20, 0.0)
	floor_body.add_child(col)
	engine.add_child(floor_body)
	return floor_body

static func create_physics_d20_body(engine: Node, pid: int) -> Dictionary:
	var die_info := create_d20_die_node()
	var body := RigidBody3D.new()
	body.mass = 1.0
	body.linear_damp = 0.65
	body.angular_damp = 1.15
	body.collision_layer = 8
	body.collision_mask = 8
	var pmat := PhysicsMaterial.new()
	pmat.bounce = 0.42
	pmat.friction = 0.72
	body.physics_material_override = pmat
	var col := CollisionShape3D.new()
	var conv := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for v in die_info["verts"]:
		pts.append(v)
	conv.points = pts
	col.shape = conv
	body.add_child(col)
	var visual_root: Node3D = die_info["node"]
	body.add_child(visual_root)

	var start_pos := Vector3(randf_range(-2.2, 2.2), randf_range(1.2, 1.8), randf_range(-2.2, 2.2))
	if "player_playmat_meshes" in engine and engine.player_playmat_meshes.has(pid) and is_instance_valid(engine.player_playmat_meshes[pid]):
		var pm_pos: Vector3 = (engine.player_playmat_meshes[pid] as Node3D).global_position
		start_pos = pm_pos + Vector3(randf_range(-0.55, 0.55), randf_range(1.15, 1.75), randf_range(-0.55, 0.55))
	body.position = start_pos
	body.basis = Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU))

	var aim_target := Vector3(randf_range(-0.9, 0.9), 0.0, randf_range(-0.9, 0.9))
	var horiz_dir := Vector3(aim_target.x - start_pos.x, 0.0, aim_target.z - start_pos.z)
	if horiz_dir.length() < 0.05:
		horiz_dir = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	horiz_dir = horiz_dir.normalized()
	var toss_strength := randf_range(2.8, 5.2)
	var arc_vy := randf_range(1.6, 3.3)
	engine.add_child(body)
	body.linear_velocity = horiz_dir * toss_strength + Vector3(0.0, arc_vy, 0.0)
	body.angular_velocity = Vector3(randf_range(-16.0, 16.0), randf_range(-14.0, 14.0), randf_range(-16.0, 16.0))
	return {"body": body, "normals": die_info["normals"]}

static func evaluate_top_d20_face(body: RigidBody3D, normals: Dictionary) -> int:
	var best_face: int = 1
	var best_dot: float = -2.0
	for f_num in normals.keys():
		var world_n: Vector3 = (body.global_transform.basis * (normals[f_num] as Vector3)).normalized()
		var d: float = world_n.dot(Vector3.UP)
		if d > best_dot:
			best_dot = d
			best_face = int(f_num)
	return best_face

static func create_d6_die_node() -> Dictionary:
	var root := Node3D.new()
	var spin_node := Node3D.new()
	spin_node.name = "SpinPivot"
	root.add_child(spin_node)
	var align_node := Node3D.new()
	align_node.name = "AlignPivot"
	spin_node.add_child(align_node)

	var die_palette: Array[Color] = [
		Color(0.08, 0.14, 0.27, 1.0),
		Color(0.48, 0.07, 0.10, 1.0),
		Color(0.06, 0.24, 0.14, 1.0),
		Color(0.24, 0.09, 0.34, 1.0),
		Color(0.09, 0.09, 0.11, 1.0),
		Color(0.92, 0.89, 0.82, 1.0),
		Color(0.68, 0.85, 0.96, 1.0),
		Color(0.66, 0.90, 0.74, 1.0),
		Color(0.95, 0.78, 0.36, 1.0),
		Color(0.94, 0.70, 0.74, 1.0),
	]
	var die_color: Color = die_palette[randi() % die_palette.size()]
	var lum: float = die_color.r * 0.299 + die_color.g * 0.587 + die_color.b * 0.114
	var is_dark: bool = lum < 0.52
	var num_color: Color = Color(0.96, 0.96, 0.98, 0.96) if is_dark else Color(0.06, 0.06, 0.08, 0.96)

	var sz: float = 0.26
	var half: float = sz * 0.5
	var body_mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(sz, sz, sz)
	body_mi.mesh = bm
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = die_color
	body_mat.metallic = 0.08
	body_mat.roughness = 0.16
	body_mat.clearcoat = 0.65
	body_mat.clearcoat_roughness = 0.12
	body_mi.set_surface_override_material(0, body_mat)
	align_node.add_child(body_mi)

	var face_defs := [
		{"num": 1, "n": Vector3.UP, "up": Vector3.FORWARD},
		{"num": 6, "n": Vector3.DOWN, "up": Vector3.BACK},
		{"num": 2, "n": Vector3.BACK, "up": Vector3.UP},
		{"num": 5, "n": Vector3.FORWARD, "up": Vector3.UP},
		{"num": 3, "n": Vector3.RIGHT, "up": Vector3.UP},
		{"num": 4, "n": Vector3.LEFT, "up": Vector3.UP},
	]
	var face_normals: Dictionary = {}
	for fd in face_defs:
		var n: Vector3 = fd["n"]
		var up_v: Vector3 = fd["up"]
		var fnum: int = int(fd["num"])
		face_normals[fnum] = n
		var lbl := Label3D.new()
		lbl.text = str(fnum)
		lbl.modulate = num_color
		lbl.outline_size = 0
		lbl.font_size = 34
		lbl.pixel_size = 0.0044
		lbl.double_sided = false
		var right_v: Vector3 = up_v.cross(n).normalized()
		var ortho_up: Vector3 = n.cross(right_v).normalized()
		lbl.basis = Basis(right_v, ortho_up, n)
		lbl.position = n * (half + 0.003)
		align_node.add_child(lbl)
		if is_dark:
			MagicRules.apply_label3d_shadow(lbl, Vector3(0.004, -0.005, -0.001), 0.65)
	return {"node": root, "spin": spin_node, "align": align_node, "normals": face_normals, "size": sz}

static func create_physics_d6_body(engine: Node, pid: int) -> Dictionary:
	var die_info := create_d6_die_node()
	var body := RigidBody3D.new()
	body.mass = 1.0
	body.linear_damp = 0.65
	body.angular_damp = 1.15
	body.collision_layer = 8
	body.collision_mask = 8
	var pmat := PhysicsMaterial.new()
	pmat.bounce = 0.40
	pmat.friction = 0.72
	body.physics_material_override = pmat
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var sz: float = float(die_info["size"])
	box.size = Vector3(sz, sz, sz)
	col.shape = box
	body.add_child(col)
	body.add_child(die_info["node"])
	var start_pos := Vector3(randf_range(-2.2, 2.2), randf_range(1.2, 1.8), randf_range(-2.2, 2.2))
	if "player_playmat_meshes" in engine and engine.player_playmat_meshes.has(pid) and is_instance_valid(engine.player_playmat_meshes[pid]):
		var pm_pos: Vector3 = (engine.player_playmat_meshes[pid] as Node3D).global_position
		start_pos = pm_pos + Vector3(randf_range(-0.55, 0.55), randf_range(1.15, 1.75), randf_range(-0.55, 0.55))
	body.position = start_pos
	body.basis = Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU))
	var aim_target := Vector3(randf_range(-0.9, 0.9), 0.0, randf_range(-0.9, 0.9))
	var horiz_dir := Vector3(aim_target.x - start_pos.x, 0.0, aim_target.z - start_pos.z)
	if horiz_dir.length() < 0.05:
		horiz_dir = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	horiz_dir = horiz_dir.normalized()
	engine.add_child(body)
	body.linear_velocity = horiz_dir * randf_range(2.8, 5.0) + Vector3(0.0, randf_range(1.6, 3.1), 0.0)
	body.angular_velocity = Vector3(randf_range(-16.0, 16.0), randf_range(-14.0, 14.0), randf_range(-16.0, 16.0))
	return {"body": body, "normals": die_info["normals"]}

static func roll_3d_die_for_player(engine: Node, pid: int, sides: int = 20, reason: String = "") -> int:
	var roll_val: int = randi_range(1, maxi(2, sides))
	if _get_eb(engine): _get_eb(engine).play_sfx("dice")
	if engine.event_ledger:
		engine.event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": "P%d rolled %d (d%d)%s" % [pid, roll_val, sides, (" — " + reason) if not reason.is_empty() else ""]})
	if engine.get_tree() != null and engine.player_playmat_meshes.has(pid):
		var d_info := create_physics_d6_body(engine, pid) if sides == 6 else create_physics_d20_body(engine, pid)
		var b: RigidBody3D = d_info["body"]
		engine.get_tree().create_timer(3.2).timeout.connect(func():
			if is_instance_valid(b): b.queue_free()
		)
	return roll_val
