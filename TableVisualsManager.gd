class_name TableVisualsManager
extends RefCounted

var engine: Node = null
static var _zone_bezier_mat: ShaderMaterial = null
signal _dice_advance_signal

func setup(p_engine: Node) -> void:
	engine = p_engine

func _get_eb() -> Node:
	return engine.get_node_or_null("/root/EventBus") if (engine and engine.is_inside_tree()) else null

func _get_rounded_playmat_base_mesh() -> ArrayMesh:
	if engine._playmat_base_mesh != null:
		return engine._playmat_base_mesh
	var hw := 3.1
	var hd := 1.725
	var r := 0.22
	var hy := 0.009
	var segs := 8
	var pts: Array[Vector2] = []
	var corners := [
		[Vector2(hw - r, -hd + r), -PI * 0.5, 0.0],
		[Vector2(hw - r, hd - r), 0.0, PI * 0.5],
		[Vector2(-hw + r, hd - r), PI * 0.5, PI],
		[Vector2(-hw + r, -hd + r), PI, PI * 1.5]
	]
	for c_info in corners:
		var cen: Vector2 = c_info[0]
		var a0: float = float(c_info[1])
		var a1: float = float(c_info[2])
		for s in range(segs + 1):
			var ang := lerpf(a0, a1, float(s) / float(segs))
			pts.append(cen + Vector2(cos(ang) * r, sin(ang) * r))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	for i in range(n):
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[(i + 1) % n]
		# Top cap triangle
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(0.0, hy, 0.0))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(p0.x, hy, p0.y))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(p1.x, hy, p1.y))
		# Side quad
		var d := (p1 - p0).normalized()
		var sn := Vector3(d.y, 0.0, -d.x)
		var t0 := Vector3(p0.x, hy, p0.y)
		var t1 := Vector3(p1.x, hy, p1.y)
		var b0 := Vector3(p0.x, -hy, p0.y)
		var b1 := Vector3(p1.x, -hy, p1.y)
		st.set_normal(sn); st.add_vertex(t0)
		st.set_normal(sn); st.add_vertex(b0)
		st.set_normal(sn); st.add_vertex(t1)
		st.set_normal(sn); st.add_vertex(t1)
		st.set_normal(sn); st.add_vertex(b0)
		st.set_normal(sn); st.add_vertex(b1)
	engine._playmat_base_mesh = st.commit()
	return engine._playmat_base_mesh


func _create_playmat_art_material(tex: Texture2D) -> ShaderMaterial:
	if engine._playmat_top_shader == null:
		engine._playmat_top_shader = Shader.new()
		engine._playmat_top_shader.code = """
shader_type spatial;
render_mode cull_back;
uniform sampler2D playmat_tex : source_color, filter_linear_mipmap;
uniform float aspect = 2.43137;
uniform float corner_radius = 0.08627;

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(aspect, 1.0);
	float d = sd_round_box(p, vec2(aspect * 0.5, 0.5), corner_radius);
	if (d > 0.0) {
		discard;
	}
	vec3 col = texture(playmat_tex, UV).rgb;
	// Outer neoprene edge binding
	if (d > -0.012) {
		col = mix(col, vec3(0.06, 0.07, 0.09), 0.78);
	}
	// Stitched thread seam just inside the binding
	if (d <= -0.012 && d >= -0.023) {
		float perim = (abs(p.x) + abs(p.y)) * 42.0;
		float dash = fract(perim);
		if (dash < 0.62) {
			col = mix(col, vec3(0.28, 0.26, 0.23), 0.50);
		} else {
			col *= 0.45;
		}
	}
	ALBEDO = col;
	ROUGHNESS = 0.78;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = engine._playmat_top_shader
	smat.set_shader_parameter("playmat_tex", tex)
	return smat


func _get_default_player_playmat_texture() -> Texture2D:
	if engine._default_player_playmat_tex != null:
		return engine._default_player_playmat_tex
	var w := 512
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new(); rng.seed = 108
	for y in range(h):
		for x in range(w):
			var nx := absf((float(x) / float(w)) * 2.0 - 1.0)
			var ny := absf((float(y) / float(h)) * 2.0 - 1.0)
			var edge := maxf(nx, ny)
			var grain := rng.randf_range(-0.015, 0.015)
			var base_r := 0.09 - edge * 0.03 + grain
			var base_g := 0.11 - edge * 0.03 + grain
			var base_b := 0.15 - edge * 0.03 + grain
			# Stitched gold double border
			var is_outer := (x >= 8 and x <= w - 9 and y >= 8 and y <= h - 9) and (x < 11 or x > w - 12 or y < 11 or y > h - 12)
			var is_inner := (x >= 16 and x <= w - 17 and y >= 16 and y <= h - 17) and (x < 18 or x > w - 19 or y < 18 or y > h - 19)
			if is_outer or is_inner:
				if ((x + y) % 6) < 4:
					img.set_pixel(x, y, Color(0.32, 0.29, 0.22, 1.0))
				else:
					img.set_pixel(x, y, Color(base_r, base_g, base_b, 1.0))
			else:
				# Subtle center ring emblem
				var dx := float(x) - float(w) * 0.5
				var dy := float(y) - float(h) * 0.5
				var rad := sqrt(dx * dx + dy * dy)
				if absf(rad - 54.0) < 1.6 or absf(rad - 42.0) < 1.1:
					img.set_pixel(x, y, Color(0.28, 0.25, 0.20, 1.0))
				else:
					img.set_pixel(x, y, Color(clampf(base_r, 0.0, 1.0), clampf(base_g, 0.0, 1.0), clampf(base_b, 0.0, 1.0), 1.0))
	engine._default_player_playmat_tex = ImageTexture.create_from_image(img)
	return engine._default_player_playmat_tex





func _generate_cosmetic_image(kind: String, preset: Dictionary) -> Image:
	var w := 256 if kind == "sleeve" else 512
	var h := 356 if kind == "sleeve" else 288
	var buf := PackedByteArray()
	buf.resize(w * h * 4)
	var c1: Color = preset.get("c1", Color(0.08, 0.10, 0.16))
	var c2: Color = preset.get("c2", Color(0.18, 0.24, 0.38))
	var c3: Color = preset.get("c3", c1.lerp(c2, 0.5))
	var acc: Color = preset.get("acc", Color(0.88, 0.72, 0.30))
	var style: String = str(preset.get("style", "sunburst"))
	var is_sleeve := (kind == "sleeve")
	var aspect := float(w) / float(h)
	var cx := float(w) * 0.5
	var cy := float(h) * 0.5
	var inv_cx := 1.0 / maxf(1.0, cx)
	var inv_cy := 1.0 / maxf(1.0, cy)
	var inv_w := 1.0 / float(w)
	var inv_h := 1.0 / float(h)
	var wubrg_cols := [
		Color(0.88, 0.82, 0.64),
		Color(0.14, 0.42, 0.78),
		Color(0.24, 0.12, 0.34),
		Color(0.72, 0.18, 0.14),
		Color(0.14, 0.48, 0.24),
	]
	var idx := 0
	for y in range(h):
		var ny := float(y) * inv_h
		var dy := (float(y) - cy) * inv_cy
		var edge_y := minf(ny, 1.0 - ny)
		for x in range(w):
			var nx := float(x) * inv_w
			var dx := (float(x) - cx) * inv_cx
			var ax := dx * aspect if not is_sleeve else dx
			var ay := dy if not is_sleeve else dy / aspect
			var r := sqrt(dx * dx + dy * dy)
			var cr := sqrt(ax * ax + ay * ay)
			var ang := atan2(ay, ax)

			# Multi-color atmospheric gradient
			var diag := clampf(nx * 0.65 + (1.0 - ny) * 0.35, 0.0, 1.0)
			var base: Color
			if style == "wubrg":
				var sector := fmod((ang + PI) / TAU * 5.0, 5.0)
				var si := int(floor(sector)) % 5
				var sf: float = sector - floorf(sector)
				var spec_col: Color = wubrg_cols[si].lerp(wubrg_cols[(si + 1) % 5], sf)
				base = c1.lerp(spec_col, clampf(0.45 + 0.30 * (1.0 - r * 0.6), 0.15, 0.75))
			else:
				var tri := c1.lerp(c3, diag)
				base = tri.lerp(c2, clampf(1.0 - r * 0.78, 0.0, 1.0) * 0.85)

			# Tactile weave / satin micro-grain
			var grain := float(((x * 37 + y * 91) ^ (x * 13 - y * 29)) & 15) / 15.0 - 0.5
			var weave := 0.0
			if not is_sleeve:
				weave = 0.024 * sin(float(x + y) * 0.75) * sin(float(x - y) * 0.75)
			var col := base.lightened(clampf(grain * 0.035 + weave, -0.05, 0.06))

			# Soft outer vignette
			var vig := clampf((r - 0.55) * 0.45, 0.0, 0.42)
			col = col.darkened(vig)

			# Thematic emblem & pattern intensity (0..1)
			var em := 0.0
			var sub_em := 0.0
			var scale_r := cr if is_sleeve else cr * 1.15

			match style:
				"sunburst":
					var rays := pow(maxf(0.0, cos(ang * 12.0)), 6.0)
					em = maxf(em, rays * clampf(1.0 - absf(scale_r - 0.42) * 3.0, 0.0, 1.0))
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.24) / 0.025, 0.0, 1.0))
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.56) / 0.014, 0.0, 1.0))
				"astrolabe":
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.48) / 0.018, 0.0, 1.0))
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.30) / 0.014, 0.0, 1.0))
					var off_r := sqrt((ax - 0.09) * (ax - 0.09) + (ay + 0.07) * (ay + 0.07))
					em = maxf(em, clampf(1.0 - absf(off_r - 0.36) / 0.014, 0.0, 1.0))
					sub_em = maxf(sub_em, clampf(1.0 - absf(sin(nx * 14.0 + cos(ny * 8.0) * 1.5)) * 2.5, 0.0, 1.0) * 0.25)
				"eclipse":
					var moon_d := sqrt((ax - 0.11) * (ax - 0.11) + ay * ay)
					if scale_r < 0.40 and moon_d > 0.31:
						em = clampf((0.40 - scale_r) * 14.0, 0.0, 1.0) * clampf((moon_d - 0.31) * 14.0, 0.0, 1.0)
					var thorns := clampf(1.0 - absf(scale_r - (0.50 + 0.04 * sin(ang * 10.0))) / 0.015, 0.0, 1.0)
					em = maxf(em, thorns * 0.8)
				"magma":
					var chev := absf(absf(ax) * 0.9 - ay)
					em = maxf(em, clampf(1.0 - absf(chev - 0.24) / 0.028, 0.0, 1.0) * (1.0 if scale_r < 0.62 else 0.0))
					var vein := absf(sin(nx * 11.0 + sin(ny * 13.0) * 2.2))
					sub_em = clampf((0.08 - vein) * 14.0, 0.0, 1.0) * 0.65
				"canopy":
					var spiral := sin(scale_r * 22.0 - ang * 3.0)
					em = clampf((spiral - 0.72) * 3.5, 0.0, 1.0) * clampf(1.0 - scale_r * 1.35, 0.0, 1.0)
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.46) / 0.016, 0.0, 1.0))
				"azorius":
					var tri_d := maxf(absf(ax) * 1.15 - ay * 0.65, ay)
					em = maxf(em, clampf(1.0 - absf(tri_d - 0.28) / 0.020, 0.0, 1.0))
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.44) / 0.016, 0.0, 1.0))
					if (absf(ax) < 0.012 or absf(ay) < 0.012) and scale_r < 0.52: sub_em = 0.45
				"dimir":
					var eye_top := sqrt(ax * ax + (ay + 0.22) * (ay + 0.22))
					var eye_bot := sqrt(ax * ax + (ay - 0.22) * (ay - 0.22))
					em = maxf(em, clampf(1.0 - absf(eye_top - 0.38) / 0.018, 0.0, 1.0) * (1.0 if ay > -0.18 else 0.0))
					em = maxf(em, clampf(1.0 - absf(eye_bot - 0.38) / 0.018, 0.0, 1.0) * (1.0 if ay < 0.18 else 0.0))
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.12) / 0.018, 0.0, 1.0))
				"rakdos":
					var slash := clampf(1.0 - absf(ax * 0.85 - ay * 0.75) / 0.032, 0.0, 1.0) * (1.0 if scale_r < 0.68 else 0.0)
					var spike := clampf(1.0 - absf(scale_r - (0.44 + 0.08 * absf(sin(ang * 5.0)))) / 0.018, 0.0, 1.0)
					em = maxf(slash, spike)
				"gruul":
					var c_a := clampf(1.0 - absf((ax - 0.10) * 0.9 - ay * 0.5) / 0.022, 0.0, 1.0)
					var c_b := clampf(1.0 - absf(ax * 0.9 - ay * 0.5) / 0.025, 0.0, 1.0)
					var c_c := clampf(1.0 - absf((ax + 0.10) * 0.9 - ay * 0.5) / 0.022, 0.0, 1.0)
					em = maxf(c_a, maxf(c_b, c_c)) * (1.0 if scale_r < 0.54 else 0.0)
				"selesnya":
					var petal := absf(cos(ang * 4.0)) * 0.24 + 0.24
					em = maxf(em, clampf(1.0 - absf(scale_r - petal) / 0.018, 0.0, 1.0))
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.50) / 0.014, 0.0, 1.0))
				"orzhov":
					var rose := absf(sin(ang * 8.0)) * 0.12 + 0.34
					em = maxf(em, clampf(1.0 - absf(scale_r - rose) / 0.016, 0.0, 1.0))
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.22) / 0.016, 0.0, 1.0))
					if absf(ax) < 0.014 and scale_r < 0.48: sub_em = 0.5
				"izzet":
					var arc1 := clampf(1.0 - absf(ay - 0.18 * sin(ax * 11.0)) / 0.024, 0.0, 1.0) * (1.0 if scale_r < 0.58 else 0.0)
					var ring := clampf(1.0 - absf(scale_r - 0.42) / 0.016, 0.0, 1.0)
					em = maxf(arc1, ring)
				"golgari":
					var hex_d := maxf(absf(ax) * 0.866 + absf(ay) * 0.5, absf(ay))
					em = maxf(em, clampf(1.0 - absf(hex_d - 0.36) / 0.020, 0.0, 1.0))
					em = maxf(em, clampf(1.0 - absf(hex_d - 0.20) / 0.016, 0.0, 1.0))
				"boros":
					var wing := clampf(1.0 - absf(absf(ax) * 0.8 + ay * 0.5 - 0.34) / 0.024, 0.0, 1.0) * (1.0 if scale_r < 0.58 else 0.0)
					var blade := clampf(1.0 - absf(ax) / 0.020, 0.0, 1.0) * (1.0 if absf(ay) < 0.48 else 0.0)
					em = maxf(wing, blade)
				"simic":
					var h1 := clampf(1.0 - absf(ax - 0.18 * sin(ay * 9.0)) / 0.022, 0.0, 1.0) * (1.0 if absf(ay) < 0.54 else 0.0)
					var h2 := clampf(1.0 - absf(ax + 0.18 * sin(ay * 9.0)) / 0.022, 0.0, 1.0) * (1.0 if absf(ay) < 0.54 else 0.0)
					em = maxf(h1, h2)
				"bant":
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.48) / 0.018, 0.0, 1.0))
					var tri3 := absf(cos(ang * 1.5)) * 0.22 + 0.20
					em = maxf(em, clampf(1.0 - absf(scale_r - tri3) / 0.018, 0.0, 1.0))
				"esper":
					var oct := maxf(maxf(absf(ax), absf(ay)), (absf(ax) + absf(ay)) * 0.707)
					em = maxf(em, clampf(1.0 - absf(oct - 0.42) / 0.018, 0.0, 1.0))
					em = maxf(em, clampf(1.0 - absf(oct - 0.26) / 0.014, 0.0, 1.0))
					if (x % 32 < 1 or y % 32 < 1): sub_em = 0.22
				"grixis":
					var crn := clampf(1.0 - absf(scale_r - (0.38 + 0.10 * sin(ang * 6.0))) / 0.020, 0.0, 1.0)
					var sw := clampf((sin(scale_r * 18.0 + ang * 2.0) - 0.65) * 3.0, 0.0, 1.0) * (0.45 if scale_r < 0.56 else 0.0)
					em = maxf(crn, sw)
				"jund":
					var fang := clampf(1.0 - absf(absf(ax) * 1.1 + ay * 0.8 - 0.36) / 0.026, 0.0, 1.0) * (1.0 if scale_r < 0.58 else 0.0)
					var f_ring := clampf(1.0 - absf(scale_r - 0.46) / 0.015, 0.0, 1.0)
					em = maxf(fang, f_ring)
				"naya":
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.48) / 0.018, 0.0, 1.0))
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.32) / 0.018, 0.0, 1.0))
					var sun3 := pow(maxf(0.0, cos(ang * 6.0)), 4.0) * (1.0 if scale_r > 0.18 and scale_r < 0.52 else 0.0)
					em = maxf(em, sun3 * 0.75)
				"abzan":
					var diam := absf(ax) + absf(ay)
					em = maxf(em, clampf(1.0 - absf(diam - 0.46) / 0.020, 0.0, 1.0))
					em = maxf(em, clampf(1.0 - absf(diam - 0.28) / 0.016, 0.0, 1.0))
				"jeskai":
					var wind := clampf(1.0 - absf(scale_r - (0.34 + 0.08 * cos(ang * 3.0))) / 0.020, 0.0, 1.0)
					var brush := clampf(1.0 - absf(scale_r - 0.48) / 0.014, 0.0, 1.0)
					em = maxf(wind, brush)
				"sultai":
					var lotus := absf(cos(ang * 3.0)) * 0.20 + 0.26
					em = maxf(em, clampf(1.0 - absf(scale_r - lotus) / 0.018, 0.0, 1.0))
					sub_em = clampf(1.0 - absf(sin(nx * 24.0) * sin(ny * 24.0)) * 4.0, 0.0, 1.0) * 0.18
				"mardu":
					var r1 := clampf(1.0 - absf(absf(ax) * 0.9 - ay - 0.16) / 0.026, 0.0, 1.0) * (1.0 if scale_r < 0.56 else 0.0)
					var r2 := clampf(1.0 - absf(absf(ax) * 0.9 - ay + 0.16) / 0.026, 0.0, 1.0) * (1.0 if scale_r < 0.56 else 0.0)
					em = maxf(r1, r2)
				"temur":
					var aur := clampf(1.0 - absf(ay - 0.16 * sin(ax * 7.0)) / 0.028, 0.0, 1.0) * (1.0 if scale_r < 0.60 else 0.0)
					var tot := clampf(1.0 - absf(scale_r - 0.44) / 0.016, 0.0, 1.0)
					em = maxf(aur, tot)
				"yore":
					var gear := 0.38 + (0.04 if cos(ang * 12.0) > 0.1 else 0.0)
					em = maxf(em, clampf(1.0 - absf(scale_r - gear) / 0.018, 0.0, 1.0))
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.22) / 0.016, 0.0, 1.0))
				"glint":
					var mael := sin(scale_r * 20.0 - ang * 4.0)
					em = clampf((mael - 0.60) * 2.5, 0.0, 1.0) * clampf(1.0 - scale_r * 1.25, 0.0, 1.0)
				"dune":
					var rip := absf(sin(scale_r * 18.0 + sin(ang * 4.0) * 0.6))
					em = clampf((0.12 - rip) * 10.0, 0.0, 1.0) * (1.0 if scale_r < 0.58 else 0.0)
				"ink":
					var fpet := absf(cos(ang * 2.0)) * 0.22 + 0.22
					em = maxf(em, clampf(1.0 - absf(scale_r - fpet) / 0.018, 0.0, 1.0))
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.48) / 0.014, 0.0, 1.0))
				"witch":
					var spire := maxf(absf(ax) * 1.4 + absf(ay) * 0.6, absf(ay) * 1.2)
					em = maxf(em, clampf(1.0 - absf(spire - 0.42) / 0.018, 0.0, 1.0))
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.26) / 0.016, 0.0, 1.0))
				"wubrg":
					var pent := 0.36 + 0.08 * cos(ang * 5.0)
					em = maxf(em, clampf(1.0 - absf(scale_r - pent) / 0.020, 0.0, 1.0))
					em = maxf(em, clampf(1.0 - absf(scale_r - 0.48) / 0.016, 0.0, 1.0))
				"wastes":
					var star4 := pow(absf(ax), 0.55) + pow(absf(ay), 0.55)
					em = maxf(em, clampf(1.0 - absf(star4 - 0.58) / 0.026, 0.0, 1.0))
					var hed := maxf(absf(ax), absf(ay))
					em = maxf(em, clampf(1.0 - absf(hed - 0.46) / 0.014, 0.0, 1.0))

			if sub_em > 0.0:
				col = col.lerp(acc, sub_em * 0.55)
			if em > 0.0:
				col = col.lerp(acc, em * 0.88)
			if scale_r < 0.11:
				col = col.lerp(acc, 0.52 * (1.0 - scale_r / 0.11))

			# Borders & corner flourishes
			var edge_x := minf(nx, 1.0 - nx)
			var border_d := minf(edge_x, edge_y)
			if is_sleeve:
				if border_d < 0.024:
					col = col.darkened(0.55)
				else:
					var b1 := clampf(1.0 - absf(border_d - 0.038) / 0.005, 0.0, 1.0)
					var b2 := clampf(1.0 - absf(border_d - 0.056) / 0.003, 0.0, 1.0)
					col = col.lerp(acc, maxf(b1 * 0.90, b2 * 0.65))
					# Corner diamond accents
					var cx_d := absf(edge_x - 0.088) + absf(edge_y - 0.068)
					if cx_d < 0.022:
						col = col.lerp(acc, clampf((0.022 - cx_d) * 55.0, 0.0, 0.9))
			else:
				if border_d < 0.022:
					col = col.darkened(0.52)
				elif absf(border_d - 0.028) < 0.004 and (((x + y) / 6) % 2 == 0):
					col = col.lerp(acc, 0.72)
				else:
					var pb := clampf(1.0 - absf(border_d - 0.044) / 0.0035, 0.0, 1.0)
					if pb > 0.0:
						col = col.lerp(acc, pb * 0.72)

			buf[idx] = clampi(int(col.r * 255.0), 0, 255)
			buf[idx + 1] = clampi(int(col.g * 255.0), 0, 255)
			buf[idx + 2] = clampi(int(col.b * 255.0), 0, 255)
			buf[idx + 3] = 255
			idx += 4

	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, buf)


func get_builtin_cosmetic_path(kind: String, preset_id: String) -> String:
	return "user://builtin_cosmetics/v2_%s_%s.png" % [kind, preset_id]


func ensure_builtin_cosmetic_file(kind: String, preset: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute("user://builtin_cosmetics")
	var out_path := get_builtin_cosmetic_path(kind, str(preset.get("id", "default")))
	if not FileAccess.file_exists(out_path):
		var img := _generate_cosmetic_image(kind, preset)
		img.save_png(out_path)
	return out_path


func ensure_builtin_cosmetic_by_path(file_path: String) -> void:
	if not file_path.begins_with("user://builtin_cosmetics/"):
		return
	if FileAccess.file_exists(file_path):
		return
	var fname := file_path.get_file()
	for kind_name in ["sleeve", "playmat"]:
		var prefix := "v2_%s_" % kind_name
		if fname.begins_with(prefix) and fname.ends_with(".png"):
			var pid_str := fname.substr(prefix.length(), fname.length() - prefix.length() - 4)
			var src: Array = engine.BUILTIN_SLEEVE_PRESETS if kind_name == "sleeve" else engine.BUILTIN_PLAYMAT_PRESETS
			for p in src:
				if str(p.get("id", "")) == pid_str:
					ensure_builtin_cosmetic_file(kind_name, p)
					return


func get_builtin_cosmetics_list(kind: String) -> Array[Dictionary]:
	var src: Array = engine.BUILTIN_SLEEVE_PRESETS if kind == "sleeve" else engine.BUILTIN_PLAYMAT_PRESETS
	var out: Array[Dictionary] = []
	for p in src:
		var pid_str := str(p["id"])
		out.append({
			"id": pid_str,
			"name": str(p["name"]),
			"subtitle": str(p.get("subtitle", "")),
			"group": str(p.get("group", "")),
			"pips": p.get("pips", []),
			"c1": p.get("c1", Color.BLACK),
			"c2": p.get("c2", Color.GRAY),
			"c3": p.get("c3", Color.DARK_GRAY),
			"acc": p.get("acc", Color.GOLD),
			"path": get_builtin_cosmetic_path(kind, pid_str),
		})
	return out


func assign_random_ai_cosmetics(ai_pids: Array) -> void:
	var slvs := get_builtin_cosmetics_list("sleeve")
	var mats := get_builtin_cosmetics_list("playmat")
	slvs.shuffle()
	mats.shuffle()
	for i in range(ai_pids.size()):
		var pid := int(ai_pids[i])
		if not slvs.is_empty():
			set_player_sleeve(pid, str(slvs[i % slvs.size()]["path"]), false)
		if not mats.is_empty():
			set_player_playmat(pid, str(mats[i % mats.size()]["path"]), false)


func _load_player_playmats() -> void:
	if not FileAccess.file_exists(engine.PLAYER_PLAYMATS_SAVE_PATH): return
	var f := FileAccess.open(engine.PLAYER_PLAYMATS_SAVE_PATH, FileAccess.READ)
	if not f: return
	var json := JSON.new()
	if json.parse(f.get_as_text()) == OK and json.get_data() is Dictionary:
		var d: Dictionary = json.get_data()
		for k in d.keys():
			var pid := int(k)
			var p := str(d[k])
			if not p.is_empty():
				ensure_builtin_cosmetic_by_path(p)
				if FileAccess.file_exists(p):
					set_player_playmat(pid, p, false)


func _save_player_playmats() -> void:
	var f := FileAccess.open(engine.PLAYER_PLAYMATS_SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(engine.player_playmats))


func set_player_playmat(pid: int, file_path: String, save_to_disk: bool = true) -> void:
	ensure_builtin_cosmetic_by_path(file_path)
	var tex: Texture2D = null
	if file_path.is_empty() or not FileAccess.file_exists(file_path):
		engine.player_playmats[pid] = ""
		tex = _get_default_player_playmat_texture()
	else:
		var img := Image.load_from_file(file_path)
		if img and not img.is_empty():
			if img.get_width() > 1024 or img.get_height() > 1024:
				img.resize(mini(img.get_width(), 1024), mini(img.get_height(), 1024), Image.INTERPOLATE_LANCZOS)
			tex = ImageTexture.create_from_image(img)
			engine.player_playmats[pid] = file_path
		else:
			engine.player_playmats[pid] = ""
			tex = _get_default_player_playmat_texture()
	if engine.player_playmat_meshes.has(pid) and is_instance_valid(engine.player_playmat_meshes[pid]):
		var mi: MeshInstance3D = engine.player_playmat_meshes[pid]
		var top_art: MeshInstance3D = mi.get_node_or_null("TopArt")
		var target_mi: MeshInstance3D = top_art if top_art != null else mi
		target_mi.set_surface_override_material(0, _create_playmat_art_material(tex))
	if save_to_disk:
		_save_player_playmats()


func _load_player_sleeves() -> void:
	if not FileAccess.file_exists(engine.SLEEVES_SAVE_PATH): return
	var f := FileAccess.open(engine.SLEEVES_SAVE_PATH, FileAccess.READ)
	if not f: return
	var json := JSON.new()
	if json.parse(f.get_as_text()) == OK and json.get_data() is Dictionary:
		var d: Dictionary = json.get_data()
		for k in d.keys():
			var pid := int(k)
			var p := str(d[k])
			if not p.is_empty():
				ensure_builtin_cosmetic_by_path(p)
				if FileAccess.file_exists(p):
					set_player_sleeve(pid, p, false)


func _save_player_sleeves() -> void:
	var f := FileAccess.open(engine.SLEEVES_SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(engine.player_sleeves))


func get_player_sleeve_texture(pid: int) -> Texture2D:
	return engine.player_sleeve_textures.get(pid, null)


func set_player_sleeve(pid: int, file_path: String, save_to_disk: bool = true) -> Texture2D:
	ensure_builtin_cosmetic_by_path(file_path)
	var tex: Texture2D = null
	if file_path.is_empty() or not FileAccess.file_exists(file_path):
		engine.player_sleeves[pid] = ""
		engine.player_sleeve_textures.erase(pid)
	else:
		var img := Image.load_from_file(file_path)
		if img and not img.is_empty():
			# Cap very large images while keeping stretchable UV aspect
			if img.get_width() > 1024 or img.get_height() > 1024:
				img.resize(mini(img.get_width(), 1024), mini(img.get_height(), 1024), Image.INTERPOLATE_LANCZOS)
			tex = ImageTexture.create_from_image(img)
			engine.player_sleeves[pid] = file_path
			engine.player_sleeve_textures[pid] = tex
		else:
			engine.player_sleeves[pid] = ""
			engine.player_sleeve_textures.erase(pid)
	if save_to_disk:
		_save_player_sleeves()
	return tex


func _setup_zone_anchors() -> void:
	engine.library_anchor = _create_anchor("LibraryAnchor", Vector3(engine.library_x, engine.library_y, engine.library_z))
	engine.graveyard_anchor = _create_anchor("GraveyardAnchor", Vector3(engine.graveyard_x, engine.graveyard_y, engine.graveyard_z))
	engine.command_zone_anchor = _create_anchor("CommandZoneAnchor", Vector3(engine.command_zone_x, engine.command_zone_y, engine.command_zone_z))
	engine.exile_anchor = _create_anchor("ExileAnchor", Vector3(engine.exile_x, engine.exile_y, engine.exile_z))

	_create_zone_frame(engine.library_anchor, Color(0.86, 0.72, 0.36, 0.55), "LIBRARY")
	_create_zone_frame(engine.graveyard_anchor, Color(0.62, 0.68, 0.78, 0.50), "GRAVEYARD")
	_create_zone_frame(engine.command_zone_anchor, Color(0.92, 0.68, 0.28, 0.60), "COMMAND")
	_create_zone_frame(engine.exile_anchor, Color(0.64, 0.52, 0.86, 0.52), "EXILE")

	engine.library_count_label = _create_centered_zone_label("LibraryCountLabel", engine.library_anchor, Color(1, 0.9, 0.6, 1))
	engine.graveyard_count_label = _create_centered_zone_label("GraveyardCountLabel", engine.graveyard_anchor, Color(1, 1, 1, 1))
	engine.commander_count_label = _create_centered_zone_label("CommanderTaxCountLabel", engine.command_zone_anchor, Color(1, 0.85, 0.4, 1))
	engine.exile_count_label = _create_centered_zone_label("ExileCountLabel", engine.exile_anchor, Color(0.78, 0.76, 0.92, 1))
	_create_zone_click_area(engine.graveyard_anchor, engine.local_player_id, "graveyard")
	_create_zone_click_area(engine.exile_anchor, engine.local_player_id, "exile")
	engine.stack_count_label = null



func _create_zone_click_area(anchor: Node3D, pid: int, zone_kind: String) -> void:
	var area := Area3D.new()
	area.name = "%s_ClickArea_%d" % [zone_kind.capitalize(), pid]
	area.input_ray_pickable = true
	area.set_meta("zone_pid", pid)
	area.set_meta("zone_kind", zone_kind)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.75, 0.35, 1.0)
	col.shape = box
	col.position = Vector3(0, 0.15, 0)
	area.add_child(col)
	anchor.add_child(area)
	area.input_event.connect(func(_cam, event, _pos, _norm, _shape):
		if engine.has_method("is_table_interaction_blocked") and engine.is_table_interaction_blocked(): return
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if zone_kind == "graveyard":
				var cards: Array = engine.graveyard_stack if pid == engine.local_player_id else engine.player_graveyards.get(pid, [])
				engine.hud_manager.open_zone_viewer("%s's Graveyard" % engine.get_player_display_name(pid), cards, pid)
			else:
				var cards: Array = engine.exile_stack if pid == engine.local_player_id else engine.player_exile.get(pid, [])
				engine.hud_manager.open_zone_viewer("%s's Exile" % engine.get_player_display_name(pid), cards, pid)
	)


func _create_anchor(node_name: String, pos: Vector3) -> Node3D:
	var anchor := Node3D.new()
	anchor.name = node_name
	anchor.position = pos
	engine.add_child(anchor)
	return anchor


func _create_anchor_child(node_name: String, pos: Vector3, parent: Node) -> Node3D:
	var anchor := Node3D.new()
	anchor.name = node_name
	anchor.position = pos
	parent.add_child(anchor)
	return anchor



func _get_zone_bezier_mat() -> ShaderMaterial:
	if _zone_bezier_mat != null:
		return _zone_bezier_mat
	var sh := Shader.new()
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
	_zone_bezier_mat = ShaderMaterial.new()
	_zone_bezier_mat.shader = sh
	_zone_bezier_mat.render_priority = -1
	return _zone_bezier_mat


func _create_zone_frame(parent_node: Node3D, border_col: Color, zone_title: String = "", slot_count: int = 1) -> void:
	if not parent_node: return
	var prev := parent_node.get_node_or_null("ZoneFrame")
	if prev:
		prev.name = "ZoneFrame_Old"
		prev.queue_free()
	var slots := maxi(1, slot_count)
	var frame_w := 0.70 * float(slots)
	var center_x := (float(slots) - 1.0) * 0.35
	var frame_root := Node3D.new()
	frame_root.name = "ZoneFrame"
	frame_root.position = Vector3(center_x, 0.004, 0.0)
	frame_root.set_meta("border_col", border_col)
	frame_root.set_meta("zone_title", zone_title)
	frame_root.set_meta("slot_count", slots)
	parent_node.add_child(frame_root)

	var pad_mesh := MeshInstance3D.new()
	var pad_box := BoxMesh.new()
	pad_box.size = Vector3(frame_w, 0.002, 0.95)
	pad_mesh.mesh = pad_box
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.04, 0.06, 0.11, 0.72)
	pad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pad_mat.roughness = 0.85
	pad_mesh.material_override = pad_mat
	pad_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame_root.add_child(pad_mesh)

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = border_col
	rim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rim_mat.roughness = 0.45
	rim_mat.metallic = 0.25
	var t_bar := 0.022
	var half_w := frame_w * 0.5 + 0.01
	for seg in [
		[Vector3(frame_w + 0.04, 0.003, t_bar), Vector3(0.0, 0.001, -0.475)],
		[Vector3(frame_w + 0.04, 0.003, t_bar), Vector3(0.0, 0.001, 0.475)],
		[Vector3(t_bar, 0.003, 0.95), Vector3(-half_w, 0.001, 0.0)],
		[Vector3(t_bar, 0.003, 0.95), Vector3(half_w, 0.001, 0.0)]
	]:
		var bar := MeshInstance3D.new()
		var b_mesh := BoxMesh.new()
		b_mesh.size = seg[0]
		bar.mesh = b_mesh
		bar.position = seg[1]
		bar.material_override = rim_mat
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		frame_root.add_child(bar)

	if not zone_title.is_empty():
		var t_lbl := Label3D.new()
		if engine.BELEREN_FONT: t_lbl.font = engine.BELEREN_FONT
		t_lbl.text = zone_title
		t_lbl.position = Vector3(0.0, 0.005, -0.42)
		t_lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		t_lbl.font_size = 20
		t_lbl.pixel_size = 0.0020
		t_lbl.outline_size = 0
		t_lbl.modulate = Color(border_col.r, border_col.g, border_col.b, 0.85)
		frame_root.add_child(t_lbl)


func update_command_zone_frame(pid: int) -> void:
	var cmd_anc: Node3D = engine.command_zone_anchor if pid == engine.local_player_id else (engine.player_stations[pid].get("command_zone") if engine.player_stations.has(pid) else null)
	if not is_instance_valid(cmd_anc): return
	var cur_cards: int = engine.player_command_zones.get(pid, []).size()
	var prev_max: int = int(engine.player_max_command_slots.get(pid, 1))
	var slots := maxi(1, maxi(cur_cards, prev_max))
	engine.player_max_command_slots[pid] = slots
	var frame_node := cmd_anc.get_node_or_null("ZoneFrame")
	var cur_slots := int(frame_node.get_meta("slot_count", 1)) if frame_node else 0
	if cur_slots != slots:
		var col := Color(0.92, 0.68, 0.28, 0.60) if pid == engine.local_player_id else Color(0.92, 0.68, 0.28, 0.52)
		_create_zone_frame(cmd_anc, col, "COMMAND", slots)
	var center_x := (float(slots) - 1.0) * 0.35
	var cmd_lbl: Label3D = engine.commander_count_label if pid == engine.local_player_id else (engine.player_zone_labels[pid].get("command") if engine.player_zone_labels.has(pid) else null)
	if is_instance_valid(cmd_lbl):
		cmd_lbl.position = Vector3(center_x, 0.022, 0.475)

func _create_centered_zone_label(label_name: String, parent_node: Node3D, modulate_color: Color) -> Label3D:
	var lbl := Label3D.new()
	if engine.BELEREN_FONT: lbl.font = engine.BELEREN_FONT
	lbl.name = label_name
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lbl.no_depth_test = true
	lbl.render_priority = 4
	lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	lbl.font_size = 52
	lbl.pixel_size = 0.0028
	lbl.modulate = modulate_color
	lbl.position = Vector3(0.0, 0.022, 0.475)
	parent_node.add_child(lbl)
	MagicRules.apply_label3d_shadow(lbl, Vector3(0.010, -0.012, -0.002), 0.85)
	var bd := MeshInstance3D.new()
	bd.name = "FlatZoneBadge"
	var qm := QuadMesh.new()
	qm.size = Vector2(0.28, 0.16)
	bd.mesh = qm
	var bd_mat := StandardMaterial3D.new()
	bd_mat.albedo_color = Color(0.04, 0.07, 0.14, 0.78)
	bd_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bd_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bd_mat.no_depth_test = true
	bd_mat.render_priority = 3
	bd.material_override = bd_mat
	bd.position = Vector3(0.0, 0.0, -0.004)
	bd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lbl.add_child(bd)
	return lbl

func _create_3d_label(label_name: String, parent_node: Node3D, modulate_color: Color, offset := Vector3(0.0, 0.4, 0.0)) -> Label3D:
	var lbl := Label3D.new()
	if engine.BELEREN_FONT: lbl.font = engine.BELEREN_FONT
	lbl.name = label_name
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 48
	lbl.pixel_size = 0.003
	lbl.modulate = modulate_color
	lbl.position = offset
	parent_node.add_child(lbl)
	MagicRules.apply_label3d_shadow(lbl, Vector3(0.014, -0.016, -0.002), 0.80)
	var bd := MeshInstance3D.new()
	bd.name = "BezierBackdrop"
	var qm := QuadMesh.new()
	qm.size = Vector2(0.32, 0.13)
	bd.mesh = qm
	bd.material_override = _get_zone_bezier_mat()
	bd.position = Vector3(0.0, 0.0, -0.006)
	bd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lbl.add_child(bd)
	return lbl


func _setup_command_info_stations() -> void:
	var station_cfgs := [
		{"id": 1, "pos": Vector3(0.0, 0.025, 1.05), "rot_y": 0.0},
		{"id": 2, "pos": Vector3(-1.15, 0.025, 0.0), "rot_y": -PI / 2.0},
		{"id": 3, "pos": Vector3(0.0, 0.025, -1.05), "rot_y": PI},
		{"id": 4, "pos": Vector3(1.15, 0.025, 0.0), "rot_y": PI / 2.0}
	]
	for sc in station_cfgs:
		var pid: int = sc["id"]
		var root := Node3D.new()
		root.name = "CommandInfoStation_%d" % pid
		root.position = sc["pos"]
		root.rotation.y = sc["rot_y"]
		engine.add_child(root)

		# Gold trim frame matching UI_BORDER
		var border_mesh := MeshInstance3D.new()
		var b_box := BoxMesh.new()
		b_box.size = Vector3(1.26, 0.014, 0.56)
		border_mesh.mesh = b_box
		var b_mat := StandardMaterial3D.new()
		b_mat.albedo_color = engine.UI_BORDER
		b_mat.metallic = 0.35
		b_mat.roughness = 0.4
		border_mesh.material_override = b_mat
		root.add_child(border_mesh)

		# Dark slate inner plate matching UI_BACKGROUND
		var bg_mesh := MeshInstance3D.new()
		var bg_box := BoxMesh.new()
		bg_box.size = Vector3(1.20, 0.018, 0.50)
		bg_mesh.mesh = bg_box
		var bg_mat := StandardMaterial3D.new()
		bg_mat.albedo_color = Color(engine.UI_BACKGROUND.r, engine.UI_BACKGROUND.g, engine.UI_BACKGROUND.b, 1.0)
		bg_mat.roughness = 0.7
		bg_mesh.material_override = bg_mat
		root.add_child(bg_mesh)

		var hover_area := Area3D.new()
		hover_area.name = "StationHoverArea_%d" % pid
		hover_area.input_ray_pickable = true
		hover_area.set_meta("station_pid", pid)
		var h_col := CollisionShape3D.new()
		var h_box := BoxShape3D.new()
		h_box.size = Vector3(1.30, 0.16, 0.60)
		h_col.shape = h_box
		hover_area.add_child(h_col)
		root.add_child(hover_area)
		var pid_cap := pid
		hover_area.mouse_entered.connect(func():
			if engine.has_method("is_table_interaction_blocked") and engine.is_table_interaction_blocked(): return
			if engine.hud_manager and engine.hud_manager.has_method("show_player_station_preview"):
				engine.hud_manager.show_player_station_preview(pid_cap)
		)
		hover_area.mouse_exited.connect(func():
			if engine.hud_manager and engine.hud_manager.has_method("hide_player_station_preview"):
				engine.hud_manager.hide_player_station_preview()
		)
		hover_area.input_event.connect(func(_cam, event, _pos, _norm, _shape):
			if engine.has_method("is_table_interaction_blocked") and engine.is_table_interaction_blocked(): return
			var is_tap: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.device != -1) or (event is InputEventScreenTouch and event.pressed)
			if not is_tap: return
			if engine.hud_manager and engine.hud_manager.active_target_callback.is_valid():
				if not engine.is_player_eliminated(pid_cap):
					engine.hud_manager.select_target(pid_cap)
				return
			if engine.turn_manager.current_turn_phase == TurnManager.TurnPhase.COMBAT_DECLARE_ATTACKERS and engine.turn_manager.is_local_player_turn():
				if engine.combat_manager and engine.combat_manager.pending_attacker != null and pid_cap != engine.local_player_id:
					if engine.combat_manager.assign_attacker_target(engine.combat_manager.pending_attacker, pid_cap):
						if engine.hud_manager: engine.hud_manager.show_toast("Attacking %s" % engine.get_player_display_name(pid_cap), Color(0.95, 0.78, 0.35, 1.0))
						engine.sync_network_state()
		)

		var name_lbl := Label3D.new()
		if engine.BELEREN_FONT: name_lbl.font = engine.BELEREN_FONT
		MagicRules.sync_label3d_shadow(name_lbl, engine.get_player_display_name(pid))
		name_lbl.position = Vector3(0.0, 0.015, -0.15)
		name_lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		name_lbl.font_size = 28
		name_lbl.outline_size = 0
		name_lbl.pixel_size = 0.0022
		name_lbl.modulate = Color(0.45, 0.95, 0.45, 1.0) if pid == engine.local_player_id else Color(0.95, 0.85, 0.55, 1.0)
		root.add_child(name_lbl)
		MagicRules.apply_label3d_shadow(name_lbl, Vector3(0.009, -0.011, -0.002), 0.80)

		var life_lbl := Label3D.new()
		if engine.BELEREN_FONT: life_lbl.font = engine.BELEREN_FONT
		life_lbl.text = str(engine.player_life.get(pid, 40))
		life_lbl.position = Vector3(0.0, 0.015, 0.01)
		life_lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		life_lbl.font_size = 56
		life_lbl.outline_size = 0
		life_lbl.pixel_size = 0.0028
		life_lbl.modulate = Color(1.0, 1.0, 1.0, 1.0)
		root.add_child(life_lbl)
		MagicRules.apply_label3d_shadow(life_lbl, Vector3(0.012, -0.015, -0.002), 0.85)

		var cmd_lbl := Label3D.new()
		if engine.BELEREN_FONT: cmd_lbl.font = engine.BELEREN_FONT
		cmd_lbl.text = ""
		cmd_lbl.position = Vector3(0.0, 0.015, 0.13)
		cmd_lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		cmd_lbl.font_size = 20
		cmd_lbl.outline_size = 0
		cmd_lbl.pixel_size = 0.0020
		cmd_lbl.modulate = Color(1.0, 0.55, 0.45, 1.0)
		root.add_child(cmd_lbl)
		MagicRules.apply_label3d_shadow(cmd_lbl, Vector3(0.008, -0.010, -0.002), 0.80)

		var st_lbl := Label3D.new()
		if engine.BELEREN_FONT: st_lbl.font = engine.BELEREN_FONT
		st_lbl.text = ""
		st_lbl.position = Vector3(0.0, 0.015, 0.21)
		st_lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		st_lbl.font_size = 16
		st_lbl.outline_size = 0
		st_lbl.pixel_size = 0.0019
		st_lbl.modulate = Color(0.55, 0.90, 1.0, 1.0)
		root.add_child(st_lbl)
		MagicRules.apply_label3d_shadow(st_lbl, Vector3(0.007, -0.009, -0.002), 0.80)
		engine.command_info_stations[pid] = {"root": root, "name": name_lbl, "life": life_lbl, "cmd": cmd_lbl, "status": st_lbl, "border_mat": b_mat}



func _load_table_settings() -> void:
	if FileAccess.file_exists(engine.TABLE_SETTINGS_PATH):
		var f := FileAccess.open(engine.TABLE_SETTINGS_PATH, FileAccess.READ)
		if f:
			var j := JSON.new()
			if j.parse(f.get_as_text()) == OK and j.get_data() is Dictionary:
				var d: Dictionary = j.get_data()
				var loaded_t := str(d.get("playmat_theme", "dark_slate"))
				engine.current_playmat_theme = loaded_t if loaded_t in engine.TABLE_SURFACES else "dark_slate"
				engine.organic_card_jitter = bool(d.get("organic_card_jitter", true))


func _save_table_settings() -> void:
	var f := FileAccess.open(engine.TABLE_SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"playmat_theme": engine.current_playmat_theme, "organic_card_jitter": engine.organic_card_jitter}))


func apply_playmat_theme(theme_id: String, _unused: String = "") -> void:
	engine.current_playmat_theme = theme_id if theme_id in engine.TABLE_SURFACES else "dark_slate"
	_save_table_settings()
	var table_mesh: MeshInstance3D = engine.get_node_or_null("tableSurface")
	if not table_mesh: return
	var mat := StandardMaterial3D.new()
	match engine.current_playmat_theme:
		"dark_slate":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var fnl := FastNoiseLite.new(); fnl.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; fnl.frequency = 0.018; fnl.fractal_octaves = 5
			var f2 := FastNoiseLite.new(); f2.seed = 91; f2.frequency = 0.09
			for y in range(512):
				for x in range(512):
					var n := clampf((fnl.get_noise_2d(x * 0.8, y * 1.4) + 0.5) * 0.72 + (f2.get_noise_2d(x, y) + 0.5) * 0.28, 0.0, 1.0)
					var cleft := smoothstep(0.47, 0.51, absf(fnl.get_noise_2d(x * 0.3 + 40, y * 0.6))) * 0.06
					img.set_pixel(x, y, Color(lerpf(0.11, 0.22, n) - cleft, lerpf(0.13, 0.25, n) - cleft, lerpf(0.17, 0.30, n) - cleft))
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.72
			mat.uv1_scale = Vector3(3, 3, 1)
		"wood":
			var wimg := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var wnl := FastNoiseLite.new(); wnl.frequency = 0.012; wnl.fractal_octaves = 4
			for wy in range(512):
				var plank_idx := int(float(wy) / 128.0)
				var seam := (wy % 128) < 2
				var plank_shift := float((plank_idx * 73) % 100)
				for wx in range(512):
					if seam:
						wimg.set_pixel(wx, wy, Color(0.11, 0.06, 0.03)); continue
					var n_val := wnl.get_noise_2d(float(wx) * 0.18 + plank_shift, float(wy) * 2.2)
					var ring := sin((float(wy) * 0.22 + n_val * 14.0)) * 0.5 + 0.5
					var grain := clampf(ring * 0.65 + (n_val + 0.5) * 0.35, 0.0, 1.0)
					wimg.set_pixel(wx, wy, Color(lerpf(0.24, 0.48, grain), lerpf(0.13, 0.27, grain), lerpf(0.06, 0.13, grain)))
			mat.albedo_texture = ImageTexture.create_from_image(wimg)
			mat.roughness = 0.46
			mat.uv1_scale = Vector3(3, 3, 1)
		"starfield":
			var simg := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var neb := FastNoiseLite.new(); neb.frequency = 0.008; neb.fractal_octaves = 4
			for y in range(512):
				for x in range(512):
					var n1 := clampf(neb.get_noise_2d(x, y) + 0.4, 0.0, 1.0)
					var n2 := clampf(neb.get_noise_2d(x + 210, y - 140) + 0.3, 0.0, 1.0)
					simg.set_pixel(x, y, Color(0.03 + n2 * 0.10, 0.04 + n1 * 0.06, 0.10 + n1 * 0.16 + n2 * 0.08))
			var rng := RandomNumberGenerator.new(); rng.seed = 42
			for _s in range(420):
				var sx := rng.randi_range(2, 509); var sy := rng.randi_range(2, 509)
				var br := rng.randf_range(0.50, 1.0)
				var star_col := Color(br * 0.88, br * 0.93, br)
				simg.set_pixel(sx, sy, star_col)
				if br > 0.86:
					for ox in [-1, 1]:
						simg.set_pixel(sx + ox, sy, star_col * 0.55)
						simg.set_pixel(sx, sy + ox, star_col * 0.55)
			mat.albedo_texture = ImageTexture.create_from_image(simg)
			mat.roughness = 0.35
			mat.uv1_scale = Vector3(3, 3, 1)
		"crimson_velvet":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var fnl := FastNoiseLite.new(); fnl.frequency = 0.015; fnl.fractal_octaves = 4
			var weave := FastNoiseLite.new(); weave.seed = 17; weave.frequency = 0.35
			for y in range(512):
				for x in range(512):
					var crush := clampf(fnl.get_noise_2d(x, y) + 0.5, 0.0, 1.0)
					var nap := (weave.get_noise_2d(x, y) + 0.5) * 0.14
					var v := clampf(crush * 0.82 + nap, 0.0, 1.0)
					img.set_pixel(x, y, Color(lerpf(0.18, 0.46, v), lerpf(0.03, 0.09, v), lerpf(0.05, 0.13, v)))
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.86
			mat.uv1_scale = Vector3(4, 4, 1)
		"emerald_marble":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var fnl := FastNoiseLite.new(); fnl.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; fnl.frequency = 0.014; fnl.fractal_octaves = 5
			for y in range(512):
				for x in range(512):
					var base_n := clampf(fnl.get_noise_2d(x * 0.7, y * 0.7) + 0.5, 0.0, 1.0)
					var turb := fnl.get_noise_2d(x * 1.3 + 120, y * 1.3 - 80) * 10.0
					var vein := pow(clampf(1.0 - absf(sin((float(x) * 0.02 + float(y) * 0.015) + turb)), 0.0, 1.0), 10.0)
					var col := Color(lerpf(0.04, 0.14, base_n), lerpf(0.18, 0.36, base_n), lerpf(0.12, 0.25, base_n))
					col = col.lerp(Color(0.72, 0.88, 0.78), vein * 0.75)
					img.set_pixel(x, y, col)
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.18
			mat.clearcoat = 0.72
			mat.uv1_scale = Vector3(3, 3, 1)
		"obsidian_grid":
			var gimg := Image.create(256, 256, false, Image.FORMAT_RGB8)
			var fnl := FastNoiseLite.new(); fnl.frequency = 0.03
			for y in range(256):
				for x in range(256):
					var is_line := (x % 64) < 2 or (y % 64) < 2
					if is_line:
						gimg.set_pixel(x, y, Color(0.14, 0.38, 0.48))
					else:
						var v := clampf((fnl.get_noise_2d(x, y) + 0.5) * 0.05, 0.0, 0.06)
						gimg.set_pixel(x, y, Color(0.03 + v, 0.04 + v, 0.07 + v))
			mat.albedo_texture = ImageTexture.create_from_image(gimg)
			mat.roughness = 0.16
			mat.clearcoat = 0.75
			mat.uv1_scale = Vector3(6, 6, 1)
		"parchment":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var fnl := FastNoiseLite.new(); fnl.frequency = 0.02; fnl.fractal_octaves = 5
			var fib := FastNoiseLite.new(); fib.seed = 33; fib.frequency = 0.22
			for y in range(512):
				for x in range(512):
					var n := clampf(fnl.get_noise_2d(x, y) + 0.5, 0.0, 1.0)
					var f := (fib.get_noise_2d(x * 1.8, y * 0.6) + 0.5) * 0.12
					var v := clampf(n * 0.85 + f, 0.0, 1.0)
					img.set_pixel(x, y, Color(lerpf(0.62, 0.82, v), lerpf(0.50, 0.71, v), lerpf(0.33, 0.52, v)))
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.84
			mat.uv1_scale = Vector3(3, 3, 1)
		"marble":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var fnl := FastNoiseLite.new(); fnl.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; fnl.frequency = 0.012; fnl.fractal_octaves = 5
			for y in range(512):
				for x in range(512):
					var base_n := clampf(fnl.get_noise_2d(x * 0.5, y * 0.5) + 0.5, 0.0, 1.0)
					var turb := fnl.get_noise_2d(x * 1.4, y * 1.4) * 11.0
					var vein := pow(clampf(1.0 - absf(sin((float(x) * 0.018 + float(y) * 0.022) + turb)), 0.0, 1.0), 12.0)
					var col := Color(lerpf(0.82, 0.94, base_n), lerpf(0.82, 0.94, base_n), lerpf(0.84, 0.96, base_n))
					col = col.lerp(Color(0.32, 0.34, 0.38), vein * 0.82)
					img.set_pixel(x, y, col)
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.14
			mat.clearcoat = 0.80
			mat.uv1_scale = Vector3(3, 3, 1)
		"frosted_glass":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var fnl := FastNoiseLite.new(); fnl.frequency = 0.012; fnl.fractal_octaves = 3
			var frost := FastNoiseLite.new(); frost.seed = 77; frost.frequency = 0.45
			for y in range(512):
				for x in range(512):
					var wave := clampf(fnl.get_noise_2d(x, y) + 0.5, 0.0, 1.0)
					var grain := (frost.get_noise_2d(x, y) + 0.5) * 0.18
					var v := clampf(wave * 0.72 + grain, 0.0, 1.0)
					img.set_pixel(x, y, Color(lerpf(0.66, 0.82, v), lerpf(0.78, 0.90, v), lerpf(0.86, 0.96, v)))
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.28
			mat.clearcoat = 0.55
			mat.uv1_scale = Vector3(3, 3, 1)
		"grassy_field":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var patch := FastNoiseLite.new(); patch.frequency = 0.014; patch.fractal_octaves = 4
			var blade := FastNoiseLite.new(); blade.seed = 55; blade.frequency = 0.35
			for y in range(512):
				for x in range(512):
					var p := clampf(patch.get_noise_2d(x, y) + 0.5, 0.0, 1.0)
					var b := clampf(blade.get_noise_2d(x * 2.2, y * 0.7) + 0.5, 0.0, 1.0)
					var v := clampf(p * 0.45 + b * 0.55, 0.0, 1.0)
					img.set_pixel(x, y, Color(lerpf(0.11, 0.27, v), lerpf(0.24, 0.49, v), lerpf(0.07, 0.16, v)))
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.90
			mat.uv1_scale = Vector3(4, 4, 1)
		"sand":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var dune := FastNoiseLite.new(); dune.frequency = 0.015; dune.fractal_octaves = 3
			var grit := FastNoiseLite.new(); grit.seed = 19; grit.frequency = 0.55
			for y in range(512):
				for x in range(512):
					var rip := sin(float(y) * 0.12 + dune.get_noise_2d(x, y) * 6.0) * 0.5 + 0.5
					var sp := (grit.get_noise_2d(x, y) + 0.5) * 0.22
					var v := clampf(rip * 0.70 + sp, 0.0, 1.0)
					img.set_pixel(x, y, Color(lerpf(0.68, 0.87, v), lerpf(0.57, 0.76, v), lerpf(0.39, 0.55, v)))
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.88
			mat.uv1_scale = Vector3(4, 4, 1)
		"dirt":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var soil := FastNoiseLite.new(); soil.frequency = 0.025; soil.fractal_octaves = 5
			var peb := FastNoiseLite.new(); peb.seed = 64; peb.frequency = 0.25
			for y in range(512):
				for x in range(512):
					var s := clampf(soil.get_noise_2d(x, y) + 0.5, 0.0, 1.0)
					var p := clampf(peb.get_noise_2d(x, y) + 0.5, 0.0, 1.0)
					var v := clampf(s * 0.65 + p * 0.35, 0.0, 1.0)
					img.set_pixel(x, y, Color(lerpf(0.20, 0.39, v), lerpf(0.14, 0.27, v), lerpf(0.09, 0.17, v)))
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.94
			mat.uv1_scale = Vector3(4, 4, 1)
		"ocean":
			var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
			var wv := FastNoiseLite.new(); wv.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; wv.frequency = 0.02; wv.fractal_octaves = 4
			var caus := FastNoiseLite.new(); caus.seed = 88; caus.frequency = 0.045; caus.fractal_type = FastNoiseLite.FRACTAL_RIDGED
			for y in range(512):
				for x in range(512):
					var swell := clampf(wv.get_noise_2d(x * 0.8, y * 1.4) + 0.5, 0.0, 1.0)
					var crest := pow(clampf(1.0 - absf(caus.get_noise_2d(x, y)), 0.0, 1.0), 4.0)
					var col := Color(lerpf(0.03, 0.08, swell), lerpf(0.18, 0.40, swell), lerpf(0.36, 0.62, swell))
					col = col.lerp(Color(0.70, 0.90, 0.98), crest * 0.45)
					img.set_pixel(x, y, col)
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 0.15
			mat.clearcoat = 0.78
			mat.uv1_scale = Vector3(4, 4, 1)
		_:
			apply_playmat_theme("dark_slate")
			return
	if mat.albedo_texture != null:
		var base_img := mat.albedo_texture.get_image()
		if base_img and not base_img.is_empty():
			var n_img := base_img.duplicate()
			if n_img.is_compressed(): n_img.decompress()
			n_img.bump_map_to_normal_map(1.8)
			mat.normal_enabled = true
			mat.normal_texture = ImageTexture.create_from_image(n_img)
			mat.normal_scale = 0.50 if engine.current_playmat_theme in ["ocean", "sand", "dirt", "wood"] else 0.28
	engine._active_table_mat = mat
	table_mesh.set_surface_override_material(0, mat)
	_ensure_table_edge_trim(table_mesh)


func spawn_impact_vfx(world_pos: Vector3, col: Color, scale_mult: float = 1.0) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.22 * scale_mult
	torus.outer_radius = 0.30 * scale_mult
	ring.mesh = torus
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(col.r, col.g, col.b, 0.9)
	ring.material_override = rmat
	engine.add_child(ring)
	ring.global_position = world_pos + Vector3(0.0, 0.08, 0.0)
	ring.scale = Vector3(0.35, 1.0, 0.35)
	var rtw := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	rtw.tween_property(ring, "scale", Vector3(2.4 * scale_mult, 0.5, 2.4 * scale_mult), 0.42)
	rtw.tween_property(rmat, "albedo_color:a", 0.0, 0.42)
	rtw.chain().tween_callback(func():
		if is_instance_valid(ring): ring.queue_free()
	)
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.06, 0.06, 0.06) * scale_mult
	for i in range(10):
		var sp := MeshInstance3D.new()
		sp.mesh = spark_mesh
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.albedo_color = col
		sp.material_override = smat
		engine.add_child(sp)
		sp.global_position = world_pos + Vector3(0.0, 0.12, 0.0)
		var ang := float(i) * (TAU / 10.0) + randf_range(-0.2, 0.2)
		var dist := randf_range(0.55, 1.15) * scale_mult
		var dest := sp.global_position + Vector3(cos(ang) * dist, randf_range(0.25, 0.65), sin(ang) * dist)
		var stw := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		stw.tween_property(sp, "global_position", dest, 0.40)
		stw.tween_property(sp, "scale", Vector3(0.1, 0.1, 0.1), 0.40)
		stw.tween_property(smat, "albedo_color:a", 0.0, 0.40)
		stw.chain().tween_callback(func():
			if is_instance_valid(sp): sp.queue_free()
		)


func spawn_floating_3d_text(target: Variant, text_str: String, col: Color) -> void:
	var world_pos := Vector3.ZERO
	if target is Node3D and is_instance_valid(target):
		world_pos = (target as Node3D).global_position + Vector3(0.0, 0.45, 0.0)
	elif target is int and engine.command_info_stations.has(int(target)):
		var root_n: Node3D = engine.command_info_stations[int(target)].get("root", null)
		if is_instance_valid(root_n):
			world_pos = root_n.global_position + Vector3(0.0, 0.35, 0.0)
		else: return
	else:
		return
	var lbl := Label3D.new()
	if engine.BELEREN_FONT: lbl.font = engine.BELEREN_FONT
	lbl.text = text_str
	lbl.font_size = 54
	lbl.outline_size = 0
	lbl.pixel_size = 0.0045
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.modulate = col
	engine.add_child(lbl)
	var flt_sh := MagicRules.apply_label3d_shadow(lbl, Vector3(0.016, -0.018, -0.002), 0.82)
	lbl.global_position = world_pos
	var tw := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "global_position", world_pos + Vector3(0.0, 0.72, 0.0), 1.05)
	tw.tween_property(lbl, "modulate:a", 0.0, 1.05).set_delay(0.25)
	if flt_sh:
		tw.tween_property(flt_sh, "modulate:a", 0.0, 1.05).set_delay(0.25)
	tw.chain().tween_callback(func():
		if is_instance_valid(lbl): lbl.queue_free()
	)


var _last_station_life: Dictionary = {}

func refresh_command_info_stations() -> void:
	var act_pid: int = engine.turn_manager.active_player_id if engine.turn_manager else 1
	for pid in engine.command_info_stations.keys():
		var st: Dictionary = engine.command_info_stations[pid]
		var name_lbl: Label3D = st["name"]
		var life_lbl: Label3D = st["life"]
		var cmd_lbl: Label3D = st["cmd"]
		if is_instance_valid(name_lbl):
			MagicRules.sync_label3d_shadow(name_lbl, engine.get_player_display_name(pid))
		var cur_life: int = int(engine.player_life.get(pid, 40))
		var had_prev := _last_station_life.has(pid)
		var prev_life: int = int(_last_station_life.get(pid, cur_life))
		_last_station_life[pid] = cur_life
		if is_instance_valid(life_lbl):
			MagicRules.sync_label3d_shadow(life_lbl, "DEAD" if cur_life <= 0 else str(cur_life))
			var base_col := Color(0.95, 0.3, 0.3, 1.0) if cur_life <= 0 else Color(1.0, 1.0, 1.0, 1.0)
			if had_prev and cur_life != prev_life and engine.is_inside_tree():
				var flash_col := Color(0.35, 1.0, 0.55, 1.0) if cur_life > prev_life else Color(1.0, 0.32, 0.28, 1.0)
				life_lbl.modulate = flash_col
				life_lbl.scale = Vector3(1.24, 1.24, 1.24)
				var l_tw := engine.create_tween().set_parallel(true)
				l_tw.tween_property(life_lbl, "scale", Vector3.ONE, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				l_tw.tween_property(life_lbl, "modulate", base_col, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			else:
				life_lbl.modulate = base_col
		if is_instance_valid(cmd_lbl):
			var cmd_map: Dictionary = engine.commander_damage.get(pid, {})
			var parts: Array[String] = []
			for cmd_card in cmd_map.keys():
				var amt := int(cmd_map[cmd_card])
				if amt > 0 and is_instance_valid(cmd_card):
					parts.append("%s %d" % [str(cmd_card.card_data.get("name", "Cmd")).split(" ")[0], amt])
			MagicRules.sync_label3d_shadow(cmd_lbl, ("Cmd: " + " · ".join(parts)) if not parts.is_empty() else "")
		var st_lbl: Label3D = st.get("status", null)
		if st_lbl and is_instance_valid(st_lbl):
			var s_parts: Array[String] = []
			if engine.monarch_player_id == pid: s_parts.append("Monarch")
			if engine.initiative_player_id == pid: s_parts.append("Initiative")
			for ps in engine.player_statuses.get(pid, []):
				s_parts.append(str(ps))
			var p_cnts: Dictionary = engine.player_counters.get(pid, {})
			for ck in p_cnts.keys():
				var cv: int = int(p_cnts[ck])
				if cv > 0: s_parts.append("%s: %d" % [str(ck).capitalize(), cv])
			var d_info: Dictionary = engine.player_dungeons.get(pid, {})
			if not d_info.is_empty():
				s_parts.append("%s (Rm %d)" % [str(d_info.get("name", "Dungeon")).left(12), int(d_info.get("room", 1))])
			MagicRules.sync_label3d_shadow(st_lbl, " · ".join(s_parts))
		var b_mat: StandardMaterial3D = st.get("border_mat", null)
		if b_mat:
			if cur_life <= 0:
				b_mat.albedo_color = Color(0.28, 0.16, 0.16, 1.0)
				b_mat.emission_enabled = false
			elif int(pid) == act_pid:
				var glow_col := Color(0.35, 0.95, 0.55)
				b_mat.albedo_color = glow_col
				b_mat.emission_enabled = true
				b_mat.emission = glow_col
				b_mat.emission_energy_multiplier = 0.85
			else:
				b_mat.albedo_color = engine.UI_BORDER
				b_mat.emission_enabled = false


func setup_tabletop_layout() -> void:
	engine.central_stack_anchor = _create_anchor("CentralStack", Vector3(0.0, 0.55, 0.0))
	_setup_command_info_stations()
	var configs := [
		{"id": 1, "station_pos": Vector3(0.0, 0.0, 5.95), "rotation_y": 0.0, "lib": Vector3(-3.85, 0.01, -1.65), "gy": Vector3(-3.85, 0.01, 0.15), "cmd": Vector3(-2.75, 0.01, -3.15), "hand_pos": Vector3(0.0, -1.0, 1.3)},
		{"id": 2, "station_pos": Vector3(5.95, 0.0, 0.0), "rotation_y": -PI / 2.0, "lib": Vector3(-3.85, 0.01, 10.25), "gy": Vector3(-3.85, 0.01, 12.05), "cmd": Vector3(-2.75, 0.01, 8.75), "hand_pos": Vector3(8.05, -1.0, 0.0)},
		{"id": 3, "station_pos": Vector3(0.0, 0.0, -5.95), "rotation_y": PI, "lib": Vector3(-3.85, 0.01, -1.65), "gy": Vector3(-3.85, 0.01, 0.15), "cmd": Vector3(-2.75, 0.01, -3.15), "hand_pos": Vector3(0.0, -1.0, -7.25)},
		{"id": 4, "station_pos": Vector3(-5.95, 0.0, 0.0), "rotation_y": PI / 2.0, "lib": Vector3(-3.85, 0.01, 10.25), "gy": Vector3(-3.85, 0.01, 12.05), "cmd": Vector3(-2.75, 0.01, 8.75), "hand_pos": Vector3(-8.05, -1.0, 0.0)}
	]
	for cfg in configs:
		var pid: int = cfg["id"]
		var station := Node3D.new()
		station.name = "Player_%d_Station" % pid
		station.position = cfg["station_pos"]
		station.rotation.y = cfg["rotation_y"]
		engine.add_child(station)

		var lib_anchor := _create_anchor_child("LibraryAnchor", cfg["lib"], station)
		var gy_anchor := _create_anchor_child("GraveyardAnchor", cfg["gy"], station)
		var cmd_anchor := _create_anchor_child("CommandZoneAnchor", cfg["cmd"], station)
		var exile_anc := _create_anchor_child("ExileAnchor", cfg["gy"] + Vector3(-1.1, 0.0, 0.0), station)
		if pid != engine.local_player_id:
			_create_zone_frame(lib_anchor, Color(0.86, 0.72, 0.36, 0.48), "LIBRARY")
			_create_zone_frame(gy_anchor, Color(0.62, 0.68, 0.78, 0.45), "GRAVEYARD")
			_create_zone_frame(cmd_anchor, Color(0.92, 0.68, 0.28, 0.52), "COMMAND")
			_create_zone_frame(exile_anc, Color(0.64, 0.52, 0.86, 0.45), "EXILE")
		var mid_z: float = (cfg["lib"].z + cfg["gy"].z) * 0.5
		var lands_anc := _create_anchor_child("BattlefieldLandsAnchor", Vector3(0.0, 0.028, cfg["gy"].z + 0.20), station)
		var support_anc := _create_anchor_child("BattlefieldSupportAnchor", Vector3(0.0, 0.028, mid_z), station)
		var non_lands_anc := _create_anchor_child("BattlefieldNonLandsAnchor", Vector3(0.0, 0.028, cfg["lib"].z - 0.20), station)

		var pm_mesh := MeshInstance3D.new()
		pm_mesh.name = "Player_%d_Playmat" % pid
		pm_mesh.mesh = _get_rounded_playmat_base_mesh()
		var edge_mat := StandardMaterial3D.new()
		edge_mat.albedo_color = Color(0.06, 0.07, 0.09, 1.0)
		edge_mat.roughness = 0.88
		pm_mesh.set_surface_override_material(0, edge_mat)

		var top_art := MeshInstance3D.new()
		top_art.name = "TopArt"
		var pm_plane := PlaneMesh.new()
		pm_plane.size = Vector2(6.2, 3.45)
		top_art.mesh = pm_plane
		top_art.position = Vector3(0.0, 0.0094, 0.0)
		top_art.set_surface_override_material(0, _create_playmat_art_material(_get_default_player_playmat_texture()))
		pm_mesh.add_child(top_art)
		if pid == engine.local_player_id:
			engine.add_child(pm_mesh)
			pm_mesh.position = Vector3(0.0, 0.009, 5.20)
		else:
			station.add_child(pm_mesh)
			pm_mesh.position = Vector3(0.0, 0.009, (cfg["gy"].z + cfg["lib"].z) * 0.5)
		engine.player_playmat_meshes[pid] = pm_mesh

		var hand_cont: Node3D = null
		if pid == engine.local_player_id:
			hand_cont = _create_anchor_child("HandContainer", cfg["hand_pos"], station)
		else:
			# Instantiate placeholder Camera3D + HandContainer for opponent stations
			var opp_cam := Camera3D.new()
			opp_cam.name = "Player_%d_Camera" % pid
			opp_cam.current = false
			opp_cam.position = Vector3(0.0, 2.6, cfg["gy"].z + 2.2)
			opp_cam.rotation = Vector3(deg_to_rad(-36.0), 0.0, 0.0)
			station.add_child(opp_cam)
			engine.player_cameras[pid] = opp_cam
			hand_cont = _create_anchor_child("HandContainer", Vector3(0.0, -0.9, -1.5), opp_cam)

		var lib_lbl: Label3D = null
		var gy_lbl: Label3D = null
		var cmd_lbl: Label3D = null
		var ex_lbl: Label3D = null
		if pid != engine.local_player_id:
			lib_lbl = _create_centered_zone_label("LibraryCountLabel", lib_anchor, Color(1, 0.9, 0.6, 1))
			gy_lbl = _create_centered_zone_label("GraveyardCountLabel", gy_anchor, Color(1, 1, 1, 1))
			cmd_lbl = _create_centered_zone_label("CommanderTaxCountLabel", cmd_anchor, Color(1, 0.85, 0.4, 1))
			ex_lbl = _create_centered_zone_label("ExileCountLabel", exile_anc, Color(0.78, 0.76, 0.92, 1))
			_create_zone_click_area(gy_anchor, pid, "graveyard")
			_create_zone_click_area(exile_anc, pid, "exile")

		engine.player_stations[pid] = {
			"station": station, "library": lib_anchor, "graveyard": gy_anchor,
			"command_zone": cmd_anchor, "exile": exile_anc,
			"lands_anchor": lands_anc, "support_anchor": support_anc, "non_lands_anchor": non_lands_anc,
			"hand_container": hand_cont, "config": cfg
		}
		engine.player_zone_labels[pid] = {"library": lib_lbl, "graveyard": gy_lbl, "command": cmd_lbl, "exile": ex_lbl}
		engine.player_libraries[pid] = []; engine.player_graveyards[pid] = []; engine.player_exile[pid] = []; engine.player_hands[pid] = []
		engine.player_command_zones[pid] = []; engine.player_battlefield_lands[pid] = []; engine.player_battlefield_non_lands[pid] = []
		engine.player_hand_containers[pid] = hand_cont


func spawn_mana_produced_animation(card_node: Variant, colors: Array) -> void:
	var unique_colors := []
	for c in colors:
		if not c in unique_colors: unique_colors.append(c)
	var total := unique_colors.size()
	for i in range(total):
		var c: String = unique_colors[i]
		if not engine.MANA_ICONS.has(c): continue
		var tex: Texture2D = load(engine.MANA_ICONS[c])
		if not tex: continue

		var sprite := Sprite3D.new()
		sprite.texture = tex
		sprite.pixel_size = 0.0006
		sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sprite.transparent = true; sprite.no_depth_test = true
		engine.add_child(sprite)
		if card_node is Node3D and is_instance_valid(card_node): sprite.global_transform = card_node.global_transform
		elif card_node is Vector3: sprite.global_position = card_node
		else: sprite.global_position = engine.central_stack_anchor.global_position
		sprite.position.y += 0.25
		if total > 1: sprite.position.x += (float(i) - float(total - 1) / 2.0) * 0.15

		var tween := engine.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(sprite, "position:y", sprite.position.y + 0.8, 1.2)
		tween.tween_property(sprite, "modulate:a", 0.0, 1.2)
		var spr_id := sprite.get_instance_id()
		tween.chain().tween_callback(func():
			var sr := instance_from_id(spr_id)
			if sr and is_instance_valid(sr): sr.queue_free()
		)


func _decode_image_buffer(bytes: PackedByteArray) -> Image:
	if bytes.is_empty(): return null
	var img := Image.new()
	if img.load_webp_from_buffer(bytes) == OK: return img
	if img.load_jpg_from_buffer(bytes) == OK: return img
	if img.load_png_from_buffer(bytes) == OK: return img
	return null


func set_player_sleeve_bytes(pid: int, raw_bytes: PackedByteArray) -> void:
	var img := _decode_image_buffer(raw_bytes)
	if img != null:
		engine.player_sleeve_textures[pid] = ImageTexture.create_from_image(img)


func set_player_playmat_bytes(pid: int, raw_bytes: PackedByteArray) -> void:
	var img := _decode_image_buffer(raw_bytes)
	if img != null:
		var tex := ImageTexture.create_from_image(img)
		if engine.player_playmat_meshes.has(pid) and is_instance_valid(engine.player_playmat_meshes[pid]):
			var mi: MeshInstance3D = engine.player_playmat_meshes[pid]
			var top_art: MeshInstance3D = mi.get_node_or_null("TopArt")
			var target_mi: MeshInstance3D = top_art if top_art != null else mi
			target_mi.set_surface_override_material(0, _create_playmat_art_material(tex))


func play_room_entry_transition(from_canvas: CanvasLayer = null) -> void:
	var cam := engine.get_node_or_null("Camera3D") as CameraControls
	if cam != null:
		var end_pos: Vector3 = cam.home_position
		var start_pos: Vector3 = end_pos + Vector3(0.0, 2.4, 3.6).rotated(Vector3.UP, cam.home_rotation.y)
		cam.position = start_pos
		var cam_tw := engine.create_tween()
		cam_tw.tween_property(cam, "position", end_pos, 1.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var vp_sz := engine.get_viewport().get_visible_rect().size
	if from_canvas != null and is_instance_valid(from_canvas):
		from_canvas.layer = 195
		var c_tw := from_canvas.create_tween().set_parallel(true)
		for ch in from_canvas.get_children():
			if ch is Control:
				var ctrl := ch as Control
				ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				ctrl.pivot_offset = vp_sz * 0.5
				c_tw.tween_property(ctrl, "scale", Vector2(1.26, 1.26), 1.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
				c_tw.tween_property(ctrl, "modulate:a", 0.0, 1.20).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		c_tw.chain().tween_callback(func():
			if is_instance_valid(from_canvas): from_canvas.queue_free()
		)
	else:
		var veil := CanvasLayer.new()
		veil.name = "RoomEntryVeil"
		veil.layer = 195
		engine.add_child(veil)
		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color(0.145, 0.30, 0.58, 1.0), Color(0.085, 0.145, 0.27, 1.0), Color(0.055, 0.085, 0.155, 1.0)])
		grad.offsets = PackedFloat32Array([0.0, 0.52, 1.0])
		var g_tex := GradientTexture2D.new()
		g_tex.gradient = grad
		g_tex.fill = GradientTexture2D.FILL_RADIAL
		g_tex.fill_from = Vector2(0.5, 0.54)
		g_tex.fill_to = Vector2(0.5, 1.25)
		g_tex.width = 512; g_tex.height = 512
		var bg := TextureRect.new()
		bg.texture = g_tex
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.pivot_offset = vp_sz * 0.5
		veil.add_child(bg)
		var v_tw := veil.create_tween().set_parallel(true)
		v_tw.tween_property(bg, "scale", Vector2(1.26, 1.26), 1.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		v_tw.tween_property(bg, "modulate:a", 0.0, 1.25).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		v_tw.chain().tween_callback(func():
			if is_instance_valid(veil): veil.queue_free()
		)


func move_local_camera_to_seat(pid: int) -> void:
	var cam := engine.get_node_or_null("Camera3D") as CameraControls
	if not engine.player_stations.has(pid) or not cam: return
	var st: Dictionary = engine.player_stations[pid]
	var cfg: Dictionary = st.get("config", {})
	var st_node: Node3D = st.get("station", null)
	if not st_node: return
	var ry: float = float(cfg.get("rotation_y", 0.0))
	var gy_v: Vector3 = cfg.get("gy", Vector3(-3.85, 0.01, -0.3))
	var cam_local := Vector3(0.0, 3.35, gy_v.z + 2.2)
	var cam_world: Vector3 = st_node.global_position + cam_local.rotated(Vector3.UP, ry)
	var pitch_rad: float = deg_to_rad(cam.home_pitch_degrees)
	cam.home_position = cam_world
	cam.home_rotation = Vector3(pitch_rad, ry, 0.0)
	cam.position = cam_world
	cam.rotation = cam.home_rotation
	cam.target_y = cam_world.y
	engine.library_anchor = st["library"]
	engine.graveyard_anchor = st["graveyard"]
	engine.command_zone_anchor = st["command_zone"]
	engine.exile_anchor = st["exile"]


func _play_physics_d20_roll_sequence(contenders: Array[int]) -> void:
	var floor_body := DiceRoller3D.create_dice_table_floor(engine)
	var round_num := 0
	var winner_pid := contenders[0]
	while contenders.size() > 1:
		var msg := "Rolling 20-sided dice for First Player..." if round_num == 0 else "Tie for highest! Re-rolling tied players..."
		if engine.hud_manager and engine.hud_manager.has_method("show_dice_roll_banner"):
			engine.hud_manager.show_dice_roll_banner(msg)
		var active_dice: Dictionary = {}
		for pid in contenders:
			active_dice[pid] = DiceRoller3D.create_physics_d20_body(engine, pid)
		_get_eb().play_sfx("draw")
		var elapsed := 0.0
		while elapsed < 3.6:
			await engine.get_tree().create_timer(0.1).timeout
			elapsed += 0.1
			if elapsed < 0.65: continue
			var all_stopped := true
			for pid in active_dice.keys():
				var b: RigidBody3D = active_dice[pid]["body"]
				if is_instance_valid(b) and (b.linear_velocity.length() > 0.07 or b.angular_velocity.length() > 0.14):
					all_stopped = false
					break
			if all_stopped: break
		_get_eb().play_sfx("tap")
		var max_val := 0
		var r_scores: Dictionary = {}
		var roll_parts: Array[String] = []
		for pid in contenders:
			var b: RigidBody3D = active_dice[pid]["body"]
			var val: int = DiceRoller3D.evaluate_top_d20_face(b, active_dice[pid]["normals"])
			r_scores[pid] = val
			roll_parts.append("P%d: %d" % [pid, val])
			if val > max_val: max_val = val
		var tied: Array[int] = []
		for pid in contenders:
			if int(r_scores[pid]) == max_val: tied.append(pid)
		var is_final_round := (tied.size() <= 1)
		if is_final_round: winner_pid = tied[0]
		var summary := "  |  ".join(roll_parts)
		summary += ("   —   P%d (%s) goes first!" % [winner_pid, engine.get_player_display_name(winner_pid)]) if is_final_round else "   —   Tie for highest!"
		if engine.hud_manager and engine.hud_manager.has_method("show_dice_roll_banner"):
			var btn_lbl := "Continue to Game" if is_final_round else "Re-roll Tied Players"
			engine.hud_manager.show_dice_roll_banner(summary, btn_lbl, func(): _dice_advance_signal.emit())
		await _dice_advance_signal
		for pid in active_dice.keys():
			var b: RigidBody3D = active_dice[pid]["body"]
			if is_instance_valid(b): b.queue_free()
		contenders = tied
		round_num += 1
	if is_instance_valid(floor_body): floor_body.queue_free()
	if engine.hud_manager and engine.hud_manager.has_method("hide_dice_roll_banner"):
		engine.hud_manager.hide_dice_roll_banner()
	engine.starting_player_id = winner_pid
	if engine.hud_manager:
		engine.hud_manager.show_toast("P%d (%s) wins the roll and goes first!" % [winner_pid, engine.get_player_display_name(winner_pid)], Color(0.86, 0.72, 0.36, 1.0))
	engine.start_mulligan_phase()


func _play_d20_roll_sequence(rounds: Array, winner_pid: int) -> void:
	var is_host_or_solo: bool = (not engine.is_network_multiplayer()) or (engine.network_manager != null and engine.network_manager.is_hosting)
	for r_idx in range(rounds.size()):
		var r_dict: Dictionary = rounds[r_idx]
		var msg := "Rolling 20-sided dice for First Player..." if r_idx == 0 else "Tie for highest! Re-rolling tied players..."
		if engine.hud_manager and engine.hud_manager.has_method("show_dice_roll_banner"):
			engine.hud_manager.show_dice_roll_banner(msg)

		var spawned_dice: Array[Node3D] = []
		var roll_parts: Array[String] = []
		var sorted_pids: Array[int] = []
		for pid_k in r_dict.keys():
			sorted_pids.append(int(pid_k))
		sorted_pids.sort()

		for pid in sorted_pids:
			var roll_val: int = int(r_dict[pid]) if r_dict.has(pid) else int(r_dict[str(pid)])
			roll_parts.append("P%d: %d" % [pid, roll_val])

			var die_info := DiceRoller3D.create_d20_die_node()
			var die_node: Node3D = die_info["node"]
			var spin_node: Node3D = die_info["spin"]
			var align_node: Node3D = die_info["align"]
			var normals: Dictionary = die_info["normals"]
			engine.add_child(die_node)
			spawned_dice.append(die_node)

			var start_pos := Vector3(randf_range(-1.8, 1.8), randf_range(1.25, 1.75), randf_range(-1.8, 1.8))
			var seat_yaw: float = 0.0
			var seat_idx: int = sorted_pids.find(pid)
			var fan_ang: float = float(seat_idx) * (TAU / maxf(1.0, float(sorted_pids.size()))) + randf_range(-0.25, 0.25)
			var settle_pos := Vector3(cos(fan_ang) * randf_range(0.45, 0.95), 0.23, sin(fan_ang) * randf_range(0.45, 0.95))
			if engine.player_playmat_meshes.has(pid) and is_instance_valid(engine.player_playmat_meshes[pid]):
				var pm_node := engine.player_playmat_meshes[pid] as Node3D
				var pm_pos: Vector3 = pm_node.global_position
				seat_yaw = pm_node.global_rotation.y
				start_pos = pm_pos + Vector3(randf_range(-0.55, 0.55), randf_range(1.20, 1.70), randf_range(-0.55, 0.55))
				var toward_center := Vector3(-pm_pos.x, 0.0, -pm_pos.z)
				if toward_center.length() > 0.05:
					settle_pos = toward_center.normalized() * randf_range(0.35, 0.85) + Vector3(randf_range(-0.45, 0.45), 0.23, randf_range(-0.45, 0.45))

			var n_face: Vector3 = normals.get(roll_val, Vector3.UP)
			var q_align: Quaternion
			if n_face.dot(Vector3.UP) < -0.999:
				q_align = Quaternion(Vector3.RIGHT, PI)
			else:
				q_align = Quaternion(n_face, Vector3.UP)
			align_node.quaternion = Quaternion(Vector3.UP, seat_yaw) * q_align

			var apex_y: float = start_pos.y + 0.32
			die_node.global_position = start_pos
			spin_node.rotation = Vector3(TAU * 3.0 + randf_range(-0.6, 0.6), TAU * 2.5 + randf_range(-0.6, 0.6), TAU * 2.0 + randf_range(-0.6, 0.6))

			var tw := engine.create_tween()
			tw.set_parallel(true)
			tw.tween_property(spin_node, "rotation", Vector3.ZERO, 1.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(die_node, "global_position:x", settle_pos.x, 1.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(die_node, "global_position:z", settle_pos.z, 1.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

			var y_tw := engine.create_tween()
			y_tw.tween_property(die_node, "global_position:y", apex_y, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			y_tw.tween_property(die_node, "global_position:y", 0.23, 0.40).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			y_tw.tween_property(die_node, "global_position:y", 0.48, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			y_tw.tween_property(die_node, "global_position:y", 0.23, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			y_tw.tween_property(die_node, "global_position:y", 0.32, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			y_tw.tween_property(die_node, "global_position:y", settle_pos.y, 0.14).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

		_get_eb().play_sfx("draw")
		await engine.get_tree().create_timer(1.42).timeout
		_get_eb().play_sfx("tap")

		var is_final_round: bool = (r_idx == rounds.size() - 1)
		var summary := "  |  ".join(roll_parts)
		if is_final_round:
			summary += "   —   P%d (%s) goes first!" % [winner_pid, engine.get_player_display_name(winner_pid)]
		else:
			summary += "   —   Tie for highest!"

		if engine.hud_manager and engine.hud_manager.has_method("show_dice_roll_banner"):
			if is_host_or_solo:
				var btn_lbl := "Continue to Game" if is_final_round else "Re-roll Tied Players"
				engine.hud_manager.show_dice_roll_banner(summary, btn_lbl, func():
					if engine.is_network_multiplayer():
						engine.network_manager.dispatch_game_action("DICE_ADVANCE", {})
					_dice_advance_signal.emit()
				)
			else:
				engine.hud_manager.show_dice_roll_banner(summary)

		await _dice_advance_signal
		for d_node in spawned_dice:
			if is_instance_valid(d_node):
				d_node.queue_free()

	if engine.hud_manager and engine.hud_manager.has_method("hide_dice_roll_banner"):
		engine.hud_manager.hide_dice_roll_banner()
	engine.starting_player_id = winner_pid
	if engine.hud_manager:
		engine.hud_manager.show_toast("P%d (%s) wins the roll and goes first!" % [winner_pid, engine.get_player_display_name(winner_pid)], Color(0.86, 0.72, 0.36, 1.0))
	engine.start_mulligan_phase()



func _ensure_table_edge_trim(table_mesh: MeshInstance3D) -> void:
	if not is_instance_valid(table_mesh) or table_mesh.get_node_or_null("TableEdgeTrim") != null:
		return
	var trim_root := Node3D.new()
	trim_root.name = "TableEdgeTrim"
	table_mesh.add_child(trim_root)
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.16, 0.10, 0.06, 1.0)
	trim_mat.roughness = 0.38
	trim_mat.metallic = 0.22
	var aabb := table_mesh.get_aabb()
	var w: float = maxf(8.0, aabb.size.x)
	var d: float = maxf(8.0, aabb.size.z)
	var thick: float = 0.14
	var bars := [
		[Vector3(w + thick * 2.0, 0.08, thick), Vector3(0, 0.01, -d * 0.5 - thick * 0.5)],
		[Vector3(w + thick * 2.0, 0.08, thick), Vector3(0, 0.01, d * 0.5 + thick * 0.5)],
		[Vector3(thick, 0.08, d), Vector3(-w * 0.5 - thick * 0.5, 0.01, 0)],
		[Vector3(thick, 0.08, d), Vector3(w * 0.5 + thick * 0.5, 0.01, 0)]
	]
	for b in bars:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[0]
		mi.mesh = bm
		mi.position = b[1]
		mi.material_override = trim_mat
		trim_root.add_child(mi)


func roll_3d_die_for_player(pid: int, sides: int = 20, reason: String = "") -> int:
	return DiceRoller3D.roll_3d_die_for_player(engine, pid, sides, reason)


func flip_3d_coin_for_player(pid: int, reason: String = "") -> bool:
	var is_heads: bool = (randi() % 2 == 0)
	_get_eb().play_sfx("dice")
	if engine.event_ledger:
		engine.event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": "P%d flipped %s%s" % [pid, "HEADS" if is_heads else "TAILS", (" — " + reason) if not reason.is_empty() else ""]})
	if engine.get_tree() != null and engine.player_playmat_meshes.has(pid):
		var coin_root := Node3D.new()
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.18; cm.bottom_radius = 0.18; cm.height = 0.032
		mi.mesh = cm
		var c_mat := StandardMaterial3D.new()
		c_mat.albedo_color = Color(0.95, 0.78, 0.24) if is_heads else Color(0.75, 0.78, 0.84)
		c_mat.metallic = 0.85; c_mat.roughness = 0.22
		mi.material_override = c_mat
		coin_root.add_child(mi)
		var lbl := Label3D.new()
		lbl.text = "H" if is_heads else "T"
		lbl.font_size = 56; lbl.outline_size = 0
		lbl.position = Vector3(0, 0.022, 0)
		lbl.rotation_degrees = Vector3(-90, 0, 0)
		coin_root.add_child(lbl)
		MagicRules.apply_label3d_shadow(lbl, Vector3(0.008, -0.010, -0.001), 0.78)
		engine.add_child(coin_root)
		var land_pos := Vector3(0.0, 0.08, 0.0)
		if is_instance_valid(engine.player_playmat_meshes[pid]):
			var pm_node := engine.player_playmat_meshes[pid] as Node3D
			var pm_pos := pm_node.global_position
			var inward := Vector3(-pm_pos.x, 0.0, -pm_pos.z)
			if inward.length() > 0.01: inward = inward.normalized() * 0.45
			land_pos = Vector3(pm_pos.x + inward.x, 0.08, pm_pos.z + inward.z)
		coin_root.global_position = land_pos + Vector3(0, 1.35, 0)
		coin_root.rotation = Vector3(TAU * 3.0, 0, 0)
		var tw := engine.create_tween().set_parallel(true)
		tw.tween_property(coin_root, "rotation", Vector3.ZERO, 0.95).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(coin_root, "global_position", land_pos, 0.95).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		engine.get_tree().create_timer(2.4).timeout.connect(func():
			if is_instance_valid(coin_root): coin_root.queue_free()
		)
	return is_heads



func _setup_room_environment() -> void:
	RoomEnvironment3D.setup_room(engine)



func _pip_color(pip: String) -> Color:
	match pip:
		"W": return Color(0.95, 0.90, 0.72)
		"U": return Color(0.24, 0.56, 0.94)
		"B": return Color(0.46, 0.28, 0.62)
		"R": return Color(0.88, 0.28, 0.22)
		"G": return Color(0.24, 0.72, 0.36)
		"C": return Color(0.68, 0.78, 0.86)
	return Color(0.75, 0.75, 0.75)


func _make_swatch_texture(c1: Color, c2: Color, c3: Color, acc: Color) -> ImageTexture:
	var w := 96
	var h := 24
	var buf := PackedByteArray()
	buf.resize(w * h * 4)
	var idx := 0
	for y in range(h):
		for x in range(w):
			var t := float(x) / float(w - 1)
			var col := c1.lerp(c2, clampf(t * 2.0, 0.0, 1.0)) if t < 0.5 else c2.lerp(c3, clampf((t - 0.5) * 2.0, 0.0, 1.0))
			if x < 2 or x >= w - 2 or y < 2 or y >= h - 2:
				col = acc
			buf[idx] = clampi(int(col.r * 255.0), 0, 255)
			buf[idx + 1] = clampi(int(col.g * 255.0), 0, 255)
			buf[idx + 2] = clampi(int(col.b * 255.0), 0, 255)
			buf[idx + 3] = 255
			idx += 4
	return ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, buf))


func open_cosmetic_gallery_modal(parent_canvas: Node, kind: String, current_path: String, on_selected: Callable, on_custom_requested: Callable) -> void:
	if not is_instance_valid(parent_canvas):
		return
	var prev := parent_canvas.get_node_or_null("CosmeticGalleryOverlay")
	if prev:
		prev.queue_free()

	var overlay := ColorRect.new()
	overlay.name = "CosmeticGalleryOverlay"
	overlay.color = Color(0.02, 0.03, 0.06, 0.80)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	parent_canvas.add_child(overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var vp_sz := parent_canvas.get_viewport().get_visible_rect().size
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(vp_sz.x * 0.88, 980.0), minf(vp_sz.y * 0.86, 680.0))
	var pstyle := StyleBoxFlat.new()
	pstyle.bg_color = Color(0.07, 0.09, 0.14, 0.98)
	pstyle.border_color = Color(0.84, 0.68, 0.30, 0.85)
	pstyle.set_border_width_all(2)
	pstyle.set_corner_radius_all(12)
	pstyle.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", pstyle)
	center.add_child(panel)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	panel.add_child(root_v)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	root_v.add_child(hdr)

	var title := Label.new()
	title.text = "Select %s — 32 Color Identities" % ("Card Sleeve" if kind == "sleeve" else "Playmat")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", Color(0.96, 0.86, 0.56))
	hdr.add_child(title)

	var def_btn := Button.new()
	def_btn.text = "Default"
	def_btn.custom_minimum_size = Vector2(88, 34)
	def_btn.pressed.connect(func():
		overlay.queue_free()
		on_selected.call("", "Default")
	)
	hdr.add_child(def_btn)

	var cust_btn := Button.new()
	cust_btn.text = "Custom Image..."
	cust_btn.custom_minimum_size = Vector2(138, 34)
	cust_btn.pressed.connect(func():
		overlay.queue_free()
		on_custom_requested.call()
	)
	hdr.add_child(cust_btn)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(36, 34)
	close_btn.pressed.connect(func(): overlay.queue_free())
	hdr.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_v.add_child(scroll)

	var list_v := VBoxContainer.new()
	list_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_v.add_theme_constant_override("separation", 12)
	scroll.add_child(list_v)

	var items := get_builtin_cosmetics_list(kind)
	var cur_group := ""
	var grid: GridContainer = null
	var cols := 2 if vp_sz.x < 720.0 else 4

	for item in items:
		var grp := str(item.get("group", ""))
		if grp != cur_group:
			cur_group = grp
			var g_lbl := Label.new()
			g_lbl.text = grp
			g_lbl.add_theme_font_size_override("font_size", 14)
			g_lbl.add_theme_color_override("font_color", Color(0.86, 0.76, 0.48))
			list_v.add_child(g_lbl)
			grid = GridContainer.new()
			grid.columns = cols
			grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_theme_constant_override("h_separation", 8)
			grid.add_theme_constant_override("v_separation", 8)
			list_v.add_child(grid)

		var item_path := str(item["path"])
		var item_name := str(item["name"])
		var is_sel := (item_path == current_path)

		var card_btn := Button.new()
		card_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_btn.custom_minimum_size = Vector2(180, 74)
		var cstyle := StyleBoxFlat.new()
		cstyle.bg_color = Color(0.12, 0.15, 0.22, 0.95) if is_sel else Color(0.09, 0.11, 0.16, 0.90)
		cstyle.border_color = Color(0.98, 0.82, 0.34, 1.0) if is_sel else Color(0.28, 0.34, 0.46, 0.65)
		cstyle.set_border_width_all(2 if is_sel else 1)
		cstyle.set_corner_radius_all(8)
		cstyle.set_content_margin_all(8)
		card_btn.add_theme_stylebox_override("normal", cstyle)
		var chover := cstyle.duplicate()
		chover.border_color = Color(0.98, 0.84, 0.40, 1.0)
		chover.bg_color = Color(0.15, 0.19, 0.28, 0.98)
		card_btn.add_theme_stylebox_override("hover", chover)
		card_btn.add_theme_stylebox_override("focus", chover)

		var cv := VBoxContainer.new()
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.set_anchors_preset(Control.PRESET_FULL_RECT)
		cv.add_theme_constant_override("separation", 3)
		card_btn.add_child(cv)

		var top_r := HBoxContainer.new()
		top_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_r.add_theme_constant_override("separation", 5)
		cv.add_child(top_r)

		var sw := TextureRect.new()
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sw.texture = _make_swatch_texture(item["c1"], item["c2"], item["c3"], item["acc"])
		sw.custom_minimum_size = Vector2(56, 16)
		sw.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sw.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		top_r.add_child(sw)

		for pip in item.get("pips", []):
			var dot := ColorRect.new()
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dot.color = _pip_color(str(pip))
			dot.custom_minimum_size = Vector2(10, 10)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			top_r.add_child(dot)

		var nl := Label.new()
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nl.text = item_name
		nl.clip_text = true
		nl.add_theme_font_size_override("font_size", 12)
		nl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.90))
		cv.add_child(nl)

		var sl := Label.new()
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sl.text = str(item.get("subtitle", ""))
		sl.clip_text = true
		sl.add_theme_font_size_override("font_size", 10)
		sl.add_theme_color_override("font_color", Color(0.68, 0.74, 0.84))
		cv.add_child(sl)

		card_btn.pressed.connect(func():
			ensure_builtin_cosmetic_by_path(item_path)
			overlay.queue_free()
			on_selected.call(item_path, item_name)
		)
		grid.add_child(card_btn)
