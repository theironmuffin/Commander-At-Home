class_name TargetingArcManager
extends RefCounted

var engine: Node = null

func setup(p_engine: Node) -> void:
	engine = p_engine

func _get_eb() -> Node:
	return engine.get_node_or_null("/root/EventBus") if (engine and engine.is_inside_tree()) else null

func _setup_targeting_arcs() -> void:
	engine.targeting_arcs_mesh = ImmediateMesh.new()
	engine.targeting_arcs_instance = MeshInstance3D.new()
	engine.targeting_arcs_instance.name = "TargetingArcs3D"
	engine.targeting_arcs_instance.mesh = engine.targeting_arcs_mesh
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void fragment() {
	float flow = 0.5 + 0.5 * sin(UV.x * 24.0 - TIME * 7.5);
	float dash = smoothstep(0.18, 0.85, flow);
	ALBEDO = COLOR.rgb * (1.05 + 0.55 * dash);
	ALPHA = COLOR.a * (0.58 + 0.42 * dash);
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	engine.targeting_arcs_instance.material_override = mat
	engine.add_child(engine.targeting_arcs_instance)


func update_targeting_arcs() -> void:
	_update_targeting_arcs()


func _update_targeting_arcs() -> void:
	if not engine.targeting_arcs_mesh: return
	var is_live_tgt: bool = engine.hud_manager != null and engine.hud_manager.active_target_callback.is_valid() and is_instance_valid(engine.hud_manager.active_target_source) and is_instance_valid(engine.hovered_card)
	var is_att_hover: bool = is_instance_valid(engine.hovered_card) and ("attached_to" in engine.hovered_card) and is_instance_valid(engine.hovered_card.attached_to)
	var any_active: bool = (not engine.active_stack.is_empty()) or is_live_tgt or is_att_hover
	if not any_active:
		for c in engine.battlefield_non_lands:
			if is_instance_valid(c) and (bool(c.get("is_attacking")) or bool(c.get("is_blocking"))):
				any_active = true; break
	if not any_active:
		if engine._had_arcs_last_frame:
			engine.targeting_arcs_mesh.clear_surfaces()
			engine._had_arcs_last_frame = false
		return
	engine._had_arcs_last_frame = true
	engine.targeting_arcs_mesh.clear_surfaces()

	var arcs: Array = []

	# 1. Stack Spells & Abilities -> Targets
	for item in engine.active_stack:
		var src_node: Node3D = null
		var tgt_val: Variant = null
		var eff_txt := ""
		if item is Node3D and is_instance_valid(item):
			src_node = item
			if item.has_meta("chosen_target"): tgt_val = item.get_meta("chosen_target")
			eff_txt = str(MagicRules.get_card_attribute(item.card_data, "oracle_text", "")).to_lower()
		else:
			src_node = item.source_card if is_instance_valid(item.source_card) else null
			tgt_val = item.target_ref
			eff_txt = str(item.effect_text).to_lower()

		if src_node and is_instance_valid(src_node) and tgt_val != null:
			var tgt_list: Array = tgt_val if tgt_val is Array else [tgt_val]
			for single_t in tgt_list:
				var end_pos: Variant = _resolve_target_world_pos(single_t)
				if end_pos is Vector3:
					var arc_col := Color(0.30, 0.88, 1.0, 0.95)
					if "damage" in eff_txt or "destroy" in eff_txt or "exile" in eff_txt or "sacrifice" in eff_txt or "counter target" in eff_txt or "-1/-1" in eff_txt or "loses " in eff_txt or "mill" in eff_txt:
						arc_col = Color(0.98, 0.22, 0.22, 0.95)
					elif "attach" in eff_txt or "equip" in eff_txt or "gain" in eff_txt or "+1/+1" in eff_txt or "untap" in eff_txt or "hexproof" in eff_txt or "indestructible" in eff_txt or "draw" in eff_txt:
						arc_col = Color(0.24, 0.92, 0.42, 0.95)
					var is_inspected: bool = (engine.hud_manager != null and "inspected_stack_item" in engine.hud_manager and engine.hud_manager.inspected_stack_item == item)
					if is_inspected:
						arc_col = Color(1.0, 0.92, 0.30, 1.0)
					arcs.append({"start": src_node.global_position, "end": end_pos, "color": arc_col, "height": 1.15 if is_inspected else 0.9})

	if is_live_tgt and engine.hovered_card != engine.hud_manager.active_target_source:
		arcs.append({"start": engine.hud_manager.active_target_source.global_position, "end": engine.hovered_card.global_position, "color": Color(1.0, 0.88, 0.25, 0.98), "height": 1.05})
	if is_att_hover:
		arcs.append({"start": engine.hovered_card.global_position, "end": engine.hovered_card.attached_to.global_position, "color": Color(0.25, 0.92, 0.55, 0.92), "height": 0.65})

	# 2. Attacking & Blocking Creatures -> Combat Targets
	for card in engine.battlefield_non_lands:
		if not is_instance_valid(card) or not card.is_on_battlefield: continue
		if bool(card.get("is_attacking")):
			var pw_tgt: Variant = card.get_meta("attacking_target_planeswalker") if card.has_meta("attacking_target_planeswalker") else (card.get_meta("attack_target_perm") if card.has_meta("attack_target_perm") else null)
			var end_pos: Variant = null
			if pw_tgt is Node3D and is_instance_valid(pw_tgt) and bool(pw_tgt.get("is_on_battlefield")):
				end_pos = _resolve_target_world_pos(pw_tgt)
			else:
				var pid: int = int(card.get("attacking_target_player_id"))
				end_pos = _resolve_target_world_pos(pid)
			if end_pos is Vector3:
				arcs.append({"start": card.global_position, "end": end_pos, "color": Color(1.0, 0.52, 0.10, 0.95), "height": 0.75}) # Orange: attacking
		if bool(card.get("is_blocking")) and card.get("blocking_target_creature") != null:
			var atk: Node3D = card.get("blocking_target_creature")
			if is_instance_valid(atk):
				arcs.append({"start": card.global_position, "end": atk.global_position, "color": Color(1.0, 0.88, 0.18, 0.95), "height": 0.55}) # Yellow: blocking

	if arcs.is_empty(): return

	engine.targeting_arcs_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGMENTS := 28
	const RING_SIDES := 10
	const START_RADIUS := 0.068
	const END_RADIUS := 0.010
	var pulse_phase: float = float(Time.get_ticks_msec()) * 0.0045
	for arc in arcs:
		var p0: Vector3 = arc["start"] + Vector3(0.0, 0.06, 0.0)
		var p1: Vector3 = arc["end"] + Vector3(0.0, 0.06, 0.0)
		var col: Color = arc["color"]
		var h: float = arc["height"]
		var core_rings: Array[Array] = []
		var halo_rings: Array[Array] = []
		var core_cols: Array[Color] = []
		var halo_cols: Array[Color] = []
		for s in range(SEGMENTS + 1):
			var t := float(s) / float(SEGMENTS)
			var pos := p0.lerp(p1, t) + Vector3(0.0, sin(t * PI) * h, 0.0)
			var t_n := minf(1.0, t + 0.02)
			var t_p := maxf(0.0, t - 0.02)
			var pos_n := p0.lerp(p1, t_n) + Vector3(0.0, sin(t_n * PI) * h, 0.0)
			var pos_p := p0.lerp(p1, t_p) + Vector3(0.0, sin(t_p * PI) * h, 0.0)
			var fwd := (pos_n - pos_p)
			if fwd.length_squared() < 0.00001: fwd = Vector3.FORWARD
			fwd = fwd.normalized()
			var right := fwd.cross(Vector3.UP)
			if right.length_squared() < 0.001: right = fwd.cross(Vector3.RIGHT)
			right = right.normalized()
			var up_perp := right.cross(fwd).normalized()
			var wave := 0.5 + 0.5 * sin(t * TAU * 2.0 - pulse_phase)
			var edge_fade := smoothstep(0.0, 0.10, t) * smoothstep(1.0, 0.90, t)
			var base_rad := lerpf(START_RADIUS, END_RADIUS, t) * (1.0 + 0.18 * wave)
			var c_core := col.lightened(0.35 * wave)
			c_core.a = clampf(col.a * (0.68 + 0.28 * wave) * (0.35 + 0.65 * edge_fade), 0.05, 0.95)
			var c_halo := col.lightened(0.18 * wave)
			c_halo.a = clampf(col.a * (0.14 + 0.14 * wave) * edge_fade, 0.0, 0.30)
			core_cols.append(c_core)
			halo_cols.append(c_halo)
			var c_pts: Array[Vector3] = []
			var h_pts: Array[Vector3] = []
			for k in range(RING_SIDES):
				var ang := float(k) * TAU / float(RING_SIDES)
				var dir_v := right * cos(ang) + up_perp * sin(ang)
				c_pts.append(pos + dir_v * (base_rad * 0.62))
				h_pts.append(pos + dir_v * (base_rad * 1.55))
			core_rings.append(c_pts)
			halo_rings.append(h_pts)
		# Draw soft translucent outer halo first, then bright inner core with smooth per-vertex color interpolation
		for layer_i in range(2):
			var rings_arr: Array[Array] = halo_rings if layer_i == 0 else core_rings
			var cols_arr: Array[Color] = halo_cols if layer_i == 0 else core_cols
			for s in range(SEGMENTS):
				var r0: Array = rings_arr[s]
				var r1: Array = rings_arr[s + 1]
				var c0: Color = cols_arr[s]
				var c1: Color = cols_arr[s + 1]
				var u0 := float(s) / float(SEGMENTS)
				var u1 := float(s + 1) / float(SEGMENTS)
				for k in range(RING_SIDES):
					var kn := (k + 1) % RING_SIDES
					engine.targeting_arcs_mesh.surface_set_uv(Vector2(u0, 0.0)); engine.targeting_arcs_mesh.surface_set_color(c0); engine.targeting_arcs_mesh.surface_add_vertex(r0[k])
					engine.targeting_arcs_mesh.surface_set_uv(Vector2(u0, 1.0)); engine.targeting_arcs_mesh.surface_set_color(c0); engine.targeting_arcs_mesh.surface_add_vertex(r0[kn])
					engine.targeting_arcs_mesh.surface_set_uv(Vector2(u1, 0.0)); engine.targeting_arcs_mesh.surface_set_color(c1); engine.targeting_arcs_mesh.surface_add_vertex(r1[k])
					engine.targeting_arcs_mesh.surface_set_uv(Vector2(u0, 1.0)); engine.targeting_arcs_mesh.surface_set_color(c0); engine.targeting_arcs_mesh.surface_add_vertex(r0[kn])
					engine.targeting_arcs_mesh.surface_set_uv(Vector2(u1, 1.0)); engine.targeting_arcs_mesh.surface_set_color(c1); engine.targeting_arcs_mesh.surface_add_vertex(r1[kn])
					engine.targeting_arcs_mesh.surface_set_uv(Vector2(u1, 0.0)); engine.targeting_arcs_mesh.surface_set_color(c1); engine.targeting_arcs_mesh.surface_add_vertex(r1[k])
		# Pulsing ring at the target endpoint
		var ring_pulse := 0.85 + 0.15 * sin(pulse_phase * 1.4)
		var r_in := 0.14 * ring_pulse
		var r_out := 0.21 * ring_pulse
		var ring_col := col.lightened(0.25)
		ring_col.a = clampf(col.a * 0.72, 0.25, 0.88)
		const TGT_SEG := 16
		for ts in range(TGT_SEG):
			var a0 := float(ts) * TAU / float(TGT_SEG)
			var a1 := float(ts + 1) * TAU / float(TGT_SEG)
			var p_in0 := p1 + Vector3(cos(a0) * r_in, 0.01, sin(a0) * r_in)
			var p_out0 := p1 + Vector3(cos(a0) * r_out, 0.01, sin(a0) * r_out)
			var p_in1 := p1 + Vector3(cos(a1) * r_in, 0.01, sin(a1) * r_in)
			var p_out1 := p1 + Vector3(cos(a1) * r_out, 0.01, sin(a1) * r_out)
			engine.targeting_arcs_mesh.surface_set_uv(Vector2(0.5, 0.0)); engine.targeting_arcs_mesh.surface_set_color(ring_col); engine.targeting_arcs_mesh.surface_add_vertex(p_in0)
			engine.targeting_arcs_mesh.surface_set_uv(Vector2(0.5, 1.0)); engine.targeting_arcs_mesh.surface_set_color(ring_col); engine.targeting_arcs_mesh.surface_add_vertex(p_out0)
			engine.targeting_arcs_mesh.surface_set_uv(Vector2(0.5, 0.0)); engine.targeting_arcs_mesh.surface_set_color(ring_col); engine.targeting_arcs_mesh.surface_add_vertex(p_in1)
			engine.targeting_arcs_mesh.surface_set_uv(Vector2(0.5, 1.0)); engine.targeting_arcs_mesh.surface_set_color(ring_col); engine.targeting_arcs_mesh.surface_add_vertex(p_out0)
			engine.targeting_arcs_mesh.surface_set_uv(Vector2(0.5, 1.0)); engine.targeting_arcs_mesh.surface_set_color(ring_col); engine.targeting_arcs_mesh.surface_add_vertex(p_out1)
			engine.targeting_arcs_mesh.surface_set_uv(Vector2(0.5, 0.0)); engine.targeting_arcs_mesh.surface_set_color(ring_col); engine.targeting_arcs_mesh.surface_add_vertex(p_in1)
	engine.targeting_arcs_mesh.surface_end()


func _resolve_target_world_pos(target_val: Variant) -> Variant:
	if target_val is Node3D and is_instance_valid(target_val):
		return target_val.global_position
	elif target_val is int:
		var pid: int = int(target_val)
		if engine.command_info_stations.has(pid):
			var cis_root: Node3D = engine.command_info_stations[pid].get("root", null)
			if is_instance_valid(cis_root): return cis_root.global_position
		if engine.player_stations.has(pid):
			var st: Node3D = engine.player_stations[pid].get("non_lands_anchor", engine.player_stations[pid].get("station", null))
			if is_instance_valid(st): return st.global_position
	return null


