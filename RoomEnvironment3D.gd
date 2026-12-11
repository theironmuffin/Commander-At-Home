class_name RoomEnvironment3D
extends RefCounted

static func _make_painting_texture(seed_idx: int) -> ImageTexture:
	var img := Image.create(128, 96, false, Image.FORMAT_RGB8)
	var palettes := [
		[Color(0.85, 0.36, 0.22), Color(0.96, 0.72, 0.32), Color(0.22, 0.18, 0.34)], # Sunset peaks
		[Color(0.12, 0.32, 0.62), Color(0.32, 0.76, 0.88), Color(0.94, 0.92, 0.80)], # Ocean horizon
		[Color(0.14, 0.38, 0.20), Color(0.45, 0.68, 0.26), Color(0.88, 0.82, 0.56)], # Emerald glade
		[Color(0.28, 0.16, 0.44), Color(0.76, 0.38, 0.72), Color(0.96, 0.84, 0.42)], # Arcane twilight
		[Color(0.68, 0.48, 0.22), Color(0.92, 0.80, 0.48), Color(0.26, 0.42, 0.64)], # Golden plains
		[Color(0.58, 0.16, 0.18), Color(0.88, 0.52, 0.22), Color(0.18, 0.20, 0.24)]  # Volcanic dusk
	]
	var pal: Array = palettes[seed_idx % palettes.size()]
	var c_top: Color = pal[0]
	var c_mid: Color = pal[1]
	var c_bot: Color = pal[2]
	for y in range(96):
		var ty := float(y) / 95.0
		var row_col := c_top.lerp(c_mid, ty * 2.0) if ty < 0.5 else c_mid.lerp(c_bot, (ty - 0.5) * 2.0)
		for x in range(128):
			var wave := sin(float(x) * 0.08 + float(seed_idx) * 1.7) * 0.12
			var ridge := 0.58 + wave + cos(float(x) * 0.035 - float(seed_idx)) * 0.08
			var px := row_col if ty < ridge else c_bot.darkened(0.22)
			var sun_d := Vector2(float(x) - 90.0, float(y) - 28.0).length()
			if sun_d < 13.0:
				px = px.lerp(c_mid.lightened(0.45), 1.0 - sun_d / 13.0)
			img.set_pixel(x, y, px)
	return ImageTexture.create_from_image(img)

static func _make_shag_carpet_texture() -> Dictionary:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_CELLULAR
	fn.frequency = 0.22
	fn.fractal_octaves = 3
	var fn2 := FastNoiseLite.new()
	fn2.seed = 47
	fn2.frequency = 0.55
	for y in range(256):
		for x in range(256):
			var v1: float = (fn.get_noise_2d(x, y) + 0.5) * 0.65
			var v2: float = (fn2.get_noise_2d(x, y) + 0.5) * 0.35
			var shade: float = clampf(0.56 + (v1 + v2 - 0.5) * 0.24, 0.44, 0.76)
			img.set_pixel(x, y, Color(shade, shade * 0.99, shade * 0.97))
	var n_img := img.duplicate()
	n_img.bump_map_to_normal_map(2.4)
	return {
		"albedo": ImageTexture.create_from_image(img),
		"normal": ImageTexture.create_from_image(n_img)
	}

static func _make_wallpaper_texture() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var c_olive := Color(0.28, 0.34, 0.20)
	var c_cream := Color(0.88, 0.84, 0.72)
	var c_gold := Color(0.76, 0.60, 0.24)
	for y in range(256):
		var fabric := sin(float(y) * 0.45) * 0.015
		for x in range(256):
			var px := x % 128
			var col := c_olive
			if px < 58:
				col = c_olive
			elif px < 64:
				col = c_gold
			elif px < 122:
				col = c_cream
			else:
				col = c_gold
			col = Color(clampf(col.r + fabric, 0.0, 1.0), clampf(col.g + fabric, 0.0, 1.0), clampf(col.b + fabric, 0.0, 1.0))
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)

static func _make_wood_texture(base_col: Color, grain_col: Color, seed_val: int = 11) -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var fn := FastNoiseLite.new()
	fn.seed = seed_val
	fn.frequency = 0.03
	for y in range(256):
		for x in range(256):
			var n := fn.get_noise_2d(float(x) * 0.35, float(y) * 2.2)
			var ring := 0.5 + 0.5 * sin(float(y) * 0.28 + n * 7.0)
			var t := clampf(ring * 0.65 + (n + 0.5) * 0.35, 0.0, 1.0)
			img.set_pixel(x, y, base_col.lerp(grain_col, t))
	return ImageTexture.create_from_image(img)

static func _make_rug_texture() -> ImageTexture:
	var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
	var c_crimson := Color(0.44, 0.11, 0.13)
	var c_crimson_dk := Color(0.32, 0.08, 0.10)
	var c_indigo := Color(0.11, 0.15, 0.28)
	var c_teal := Color(0.14, 0.30, 0.32)
	var c_gold := Color(0.80, 0.62, 0.25)
	var c_ivory := Color(0.88, 0.82, 0.70)
	for y in range(512):
		for x in range(512):
			var edge := mini(mini(x, 511 - x), mini(y, 511 - y))
			var col := c_crimson
			if edge < 8:
				col = c_ivory if (int(float(x + y) / 4.0)) % 2 == 0 else c_gold
			elif edge < 16 or (edge >= 48 and edge < 54):
				col = c_gold
			elif edge < 48:
				var motif := (int(float(x) / 12.0) + int(float(y) / 12.0)) % 2 == 0
				var inner_d := (absi((x % 24) - 12) + absi((y % 24) - 12))
				if inner_d < 6:
					col = c_gold
				elif inner_d < 9:
					col = c_ivory
				else:
					col = c_indigo if motif else c_indigo.lightened(0.06)
			elif edge < 64:
				col = c_ivory if (int(float(x) / 8.0) + int(float(y) / 8.0)) % 2 == 0 else c_teal
			else:
				var dx := float(x) - 255.5
				var dy := float(y) - 255.5
				var dist := sqrt(dx * dx + dy * dy)
				var ang := atan2(dy, dx)
				var star_r := 82.0 + 18.0 * cos(ang * 8.0)
				if dist < 24.0:
					col = c_gold
				elif dist < 48.0:
					col = c_ivory if int(ang * 8.0 / PI + 8.0) % 2 == 0 else c_teal
				elif dist < star_r:
					col = c_indigo if dist < star_r - 8.0 else c_gold
				else:
					var lat := absf(fmod(absf(dx) + absf(dy), 48.0) - 24.0)
					if lat < 2.5:
						col = c_gold.darkened(0.25)
					elif (int(float(x) / 32.0) + int(float(y) / 32.0)) % 2 == 0:
						col = c_crimson_dk
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)

static func setup_room(engine: Node) -> void:
	if engine.get_node_or_null("GameRoomEnv") != null:
		return
	var room := Node3D.new()
	room.name = "GameRoomEnv"
	engine.add_child(room)

	# Light grey textured shag carpet floor
	var shag := _make_shag_carpet_texture()
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = shag["albedo"]
	floor_mat.albedo_color = Color(0.46, 0.10, 0.14, 1.0)
	floor_mat.normal_enabled = true
	floor_mat.normal_texture = shag["normal"]
	floor_mat.normal_scale = 0.65
	floor_mat.roughness = 0.96
	floor_mat.uv1_scale = Vector3(14.0, 14.0, 1.0)
	var floor_mi := MeshInstance3D.new()
	var floor_bm := BoxMesh.new(); floor_bm.size = Vector3(40.0, 0.2, 40.0)
	floor_mi.mesh = floor_bm; floor_mi.position = Vector3(0.0, -3.3, 0.0)
	floor_mi.material_override = floor_mat
	room.add_child(floor_mi)

	# Woven Persian-style Area Rug under the table
	var rug_mat := StandardMaterial3D.new()
	rug_mat.albedo_texture = _make_rug_texture()
	rug_mat.roughness = 0.92
	var rug_pad_mi := MeshInstance3D.new()
	var rug_pad_bm := BoxMesh.new(); rug_pad_bm.size = Vector3(16.0, 0.04, 16.0)
	var rug_pad_mat := StandardMaterial3D.new()
	rug_pad_mat.albedo_color = Color(0.28, 0.07, 0.09, 1.0); rug_pad_mat.roughness = 0.95
	rug_pad_mi.mesh = rug_pad_bm; rug_pad_mi.position = Vector3(0.0, -3.19, 0.0)
	rug_pad_mi.material_override = rug_pad_mat
	room.add_child(rug_pad_mi)
	var rug_mi := MeshInstance3D.new()
	var rug_pm := PlaneMesh.new(); rug_pm.size = Vector2(16.0, 16.0)
	rug_mi.mesh = rug_pm; rug_mi.position = Vector3(0.0, -3.168, 0.0)
	rug_mi.material_override = rug_mat
	room.add_child(rug_mi)

	# Table apron & pedestal under tableSurface
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.22, 0.13, 0.07, 1.0)
	wood_mat.roughness = 0.48
	var ped_mi := MeshInstance3D.new()
	var ped_cm := CylinderMesh.new()
	ped_cm.top_radius = 2.6; ped_cm.bottom_radius = 1.6; ped_cm.height = 3.2
	ped_mi.mesh = ped_cm; ped_mi.position = Vector3(0.0, -1.65, 0.0)
	ped_mi.material_override = wood_mat
	room.add_child(ped_mi)

	# Striped Olive/Cream/Gold Wallpaper Walls, Thin Wood Baseboard & Eggshell Ceiling
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_texture = _make_wallpaper_texture()
	wall_mat.uv1_scale = Vector3(10.0, 1.0, 1.0)
	wall_mat.roughness = 0.85
	var base_wood_mat := StandardMaterial3D.new()
	base_wood_mat.albedo_texture = _make_wood_texture(Color(0.42, 0.27, 0.15), Color(0.26, 0.16, 0.08), 31)
	base_wood_mat.uv1_scale = Vector3(8.0, 1.0, 1.0)
	base_wood_mat.roughness = 0.52
	var shelf_wood_mat := StandardMaterial3D.new()
	shelf_wood_mat.albedo_texture = _make_wood_texture(Color(0.26, 0.14, 0.08), Color(0.14, 0.07, 0.04), 73)
	shelf_wood_mat.uv1_scale = Vector3(2.0, 2.0, 1.0)
	shelf_wood_mat.roughness = 0.48
	var ceil_mat := StandardMaterial3D.new()
	ceil_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	ceil_mat.emission_enabled = true
	ceil_mat.emission = Color(0.96, 0.96, 0.96, 1.0)
	ceil_mat.emission_energy_multiplier = 0.14
	ceil_mat.roughness = 0.85

	var ceil_mi := MeshInstance3D.new()
	var ceil_bm := BoxMesh.new(); ceil_bm.size = Vector3(40.0, 0.2, 40.0)
	ceil_mi.mesh = ceil_bm; ceil_mi.position = Vector3(0.0, 10.8, 0.0)
	ceil_mi.material_override = ceil_mat
	room.add_child(ceil_mi)

	# [wall_pos, wall_rot_y, baseboard_size, baseboard_pos]
	var wall_defs := [
		[Vector3(0.0, 3.7, -19.6), 0.0, Vector3(40.0, 0.65, 0.18), Vector3(0.0, -2.875, -19.55)],
		[Vector3(0.0, 3.7, 19.6), PI, Vector3(40.0, 0.65, 0.18), Vector3(0.0, -2.875, 19.55)],
		[Vector3(-19.6, 3.7, 0.0), PI / 2.0, Vector3(0.18, 0.65, 40.0), Vector3(-19.55, -2.875, 0.0)],
		[Vector3(19.6, 3.7, 0.0), -PI / 2.0, Vector3(0.18, 0.65, 40.0), Vector3(19.55, -2.875, 0.0)],
	]
	for wd in wall_defs:
		var w_mi := MeshInstance3D.new()
		var w_qm := QuadMesh.new(); w_qm.size = Vector2(40.0, 14.0)
		w_mi.mesh = w_qm; w_mi.position = wd[0]; w_mi.rotation.y = wd[1]; w_mi.material_override = wall_mat
		room.add_child(w_mi)
		var ws_mi := MeshInstance3D.new()
		var ws_bm := BoxMesh.new(); ws_bm.size = wd[2]
		ws_mi.mesh = ws_bm; ws_mi.position = wd[3]; ws_mi.material_override = base_wood_mat
		room.add_child(ws_mi)

	# 4 Corner Bookshelves (scaled 2x) with colorful books
	var book_colors := [Color(0.62, 0.16, 0.16), Color(0.16, 0.28, 0.56), Color(0.18, 0.44, 0.22), Color(0.72, 0.52, 0.18), Color(0.42, 0.22, 0.14)]
	var shelf_positions := [
		Vector3(-15.5, 2.4, -15.5), Vector3(15.5, 2.4, -15.5),
		Vector3(-15.5, 2.4, 15.5), Vector3(15.5, 2.4, 15.5)
	]
	for sp in shelf_positions:
		var sh_root := Node3D.new()
		sh_root.position = sp
		sh_root.look_at_from_position(sp, Vector3(0.0, sp.y, 0.0), Vector3.UP)
		sh_root.scale = Vector3(2.0, 2.0, 2.0)
		var sh_mi := MeshInstance3D.new()
		var sh_bm := BoxMesh.new(); sh_bm.size = Vector3(3.0, 5.6, 0.9)
		sh_mi.mesh = sh_bm; sh_mi.material_override = shelf_wood_mat
		sh_root.add_child(sh_mi)
		for row_i in range(4):
			var row_y := -1.8 + float(row_i) * 1.15
			for b_i in range(7):
				var bk := MeshInstance3D.new()
				var bk_bm := BoxMesh.new(); bk_bm.size = Vector3(0.32, 0.78, 0.24)
				bk.mesh = bk_bm
				bk.position = Vector3(-1.05 + float(b_i) * 0.35, row_y, -0.46)
				var b_mat := StandardMaterial3D.new()
				b_mat.albedo_color = book_colors[(row_i * 7 + b_i) % book_colors.size()]
				b_mat.roughness = 0.65
				bk.material_override = b_mat
				sh_root.add_child(bk)
		room.add_child(sh_root)

	# Framed Paintings on all 4 walls
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.74, 0.56, 0.24, 1.0)
	frame_mat.metallic = 0.55; frame_mat.roughness = 0.32
	var paintings := [
		[Vector3(-6.0, 3.6, -19.48), 0.0, 0],
		[Vector3(6.0, 3.6, -19.48), 0.0, 1],
		[Vector3(-6.0, 3.6, 19.48), PI, 2],
		[Vector3(6.0, 3.6, 19.48), PI, 3],
		[Vector3(-19.48, 3.6, -6.0), PI / 2.0, 4],
		[Vector3(-19.48, 3.6, 6.0), PI / 2.0, 5],
		[Vector3(19.48, 3.6, -6.0), -PI / 2.0, 0],
		[Vector3(19.48, 3.6, 6.0), -PI / 2.0, 1],
	]
	for pt in paintings:
		var p_root := Node3D.new()
		p_root.position = pt[0]; p_root.rotation.y = pt[1]
		var fr_mi := MeshInstance3D.new()
		var fr_bm := BoxMesh.new(); fr_bm.size = Vector3(4.2, 3.1, 0.14)
		fr_mi.mesh = fr_bm; fr_mi.material_override = frame_mat
		p_root.add_child(fr_mi)
		var art_mi := MeshInstance3D.new()
		var art_qm := QuadMesh.new(); art_qm.size = Vector2(3.7, 2.6)
		art_mi.mesh = art_qm
		art_mi.position = Vector3(0.0, 0.0, 0.075)
		var art_mat := StandardMaterial3D.new()
		art_mat.albedo_texture = _make_painting_texture(int(pt[2]))
		art_mat.roughness = 0.55
		art_mi.material_override = art_mat
		p_root.add_child(art_mi)
		room.add_child(p_root)

	# Center Ceiling Dome Light Fixture + Overhead Light
	var dome_trim_mat := StandardMaterial3D.new()
	dome_trim_mat.albedo_color = Color(0.76, 0.58, 0.24, 1.0)
	dome_trim_mat.metallic = 0.72; dome_trim_mat.roughness = 0.28
	var dome_glass_mat := StandardMaterial3D.new()
	dome_glass_mat.albedo_color = Color(1.0, 0.97, 0.90, 1.0)
	dome_glass_mat.emission_enabled = true
	dome_glass_mat.emission = Color(1.0, 0.95, 0.82, 1.0)
	dome_glass_mat.emission_energy_multiplier = 2.2
	dome_glass_mat.roughness = 0.25

	var dome_ring := MeshInstance3D.new()
	var dome_ring_cm := CylinderMesh.new()
	dome_ring_cm.top_radius = 1.45; dome_ring_cm.bottom_radius = 1.45; dome_ring_cm.height = 0.14
	dome_ring.mesh = dome_ring_cm; dome_ring.position = Vector3(0.0, 10.63, 0.0)
	dome_ring.material_override = dome_trim_mat
	room.add_child(dome_ring)

	var dome_globe := MeshInstance3D.new()
	var dome_sm := SphereMesh.new()
	dome_sm.radius = 1.25; dome_sm.height = 1.2
	dome_globe.mesh = dome_sm; dome_globe.position = Vector3(0.0, 10.55, 0.0)
	dome_globe.scale = Vector3(1.0, 0.55, 1.0)
	dome_globe.material_override = dome_glass_mat
	room.add_child(dome_globe)

	var chan_light := OmniLight3D.new()
	chan_light.position = Vector3(0.0, 8.8, 0.0)
	chan_light.light_color = Color(1.0, 0.92, 0.78, 1.0)
	chan_light.light_energy = 3.1
	chan_light.omni_range = 42.0
	chan_light.shadow_enabled = false
	room.add_child(chan_light)

	var table_spot := SpotLight3D.new()
	table_spot.name = "TabletopSpotlight"
	table_spot.position = Vector3(0.0, 9.6, 0.0)
	table_spot.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	table_spot.light_color = Color(1.0, 0.96, 0.88, 1.0)
	table_spot.light_energy = 1.65
	table_spot.spot_range = 24.0
	table_spot.spot_angle = 54.0
	table_spot.spot_attenuation = 0.85
	table_spot.shadow_enabled = not (OS.get_name() in ["Android", "iOS"])
	table_spot.shadow_bias = 0.04
	room.add_child(table_spot)

	# Wall Sconces (physical fixture + warm glow) centered on all 4 walls
	var sconce_defs := [
		[Vector3(0.0, 4.4, -19.52), 0.0, Vector3(0.0, 4.8, -18.6)],
		[Vector3(0.0, 4.4, 19.52), PI, Vector3(0.0, 4.8, 18.6)],
		[Vector3(-19.52, 4.4, 0.0), PI / 2.0, Vector3(-18.6, 4.8, 0.0)],
		[Vector3(19.52, 4.4, 0.0), -PI / 2.0, Vector3(18.6, 4.8, 0.0)],
	]
	for sd in sconce_defs:
		var sc_root := Node3D.new()
		sc_root.position = sd[0]; sc_root.rotation.y = sd[1]
		var bp := MeshInstance3D.new()
		var bp_bm := BoxMesh.new(); bp_bm.size = Vector3(0.55, 0.95, 0.10)
		bp.mesh = bp_bm; bp.material_override = dome_trim_mat
		sc_root.add_child(bp)
		var arm := MeshInstance3D.new()
		var arm_bm := BoxMesh.new(); arm_bm.size = Vector3(0.12, 0.12, 0.42)
		arm.mesh = arm_bm; arm.position = Vector3(0.0, -0.05, 0.24); arm.material_override = dome_trim_mat
		sc_root.add_child(arm)
		var shade := MeshInstance3D.new()
		var shade_cm := CylinderMesh.new()
		shade_cm.top_radius = 0.34; shade_cm.bottom_radius = 0.18; shade_cm.height = 0.52
		shade.mesh = shade_cm; shade.position = Vector3(0.0, 0.25, 0.42); shade.material_override = dome_glass_mat
		sc_root.add_child(shade)
		room.add_child(sc_root)

		if not (OS.get_name() in ["Android", "iOS"]):
			var ol := OmniLight3D.new()
			ol.position = sd[2]
			ol.light_color = Color(1.0, 0.86, 0.62, 1.0)
			ol.light_energy = 2.2
			ol.omni_range = 32.0
			ol.shadow_enabled = false
			room.add_child(ol)

	if DisplayServer.get_name() != "headless":
		var we := WorldEnvironment.new()
		we.name = "RoomWorldEnvironment"
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.03, 0.04, 0.07, 1.0)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.20, 0.22, 0.28, 1.0)
		env.ambient_light_energy = 0.42
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.glow_enabled = true
		env.glow_intensity = 0.42
		env.glow_bloom = 0.10
		env.glow_hdr_threshold = 1.08
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
		we.environment = env
		room.add_child(we)
