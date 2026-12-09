class_name DungeonManager
extends RefCounted

const DUNGEONS := {
	"Lost Mine of Phandelver": {
		"start": "cave_entrance",
		"rooms": {
			"cave_entrance": {"name": "Cave Entrance", "effect": "Scry 1.", "next": ["goblin_lair", "mine_tunnels"]},
			"goblin_lair": {"name": "Goblin Lair", "effect": "Create a 1/1 red Goblin creature token.", "next": ["storeroom", "dark_pool"]},
			"mine_tunnels": {"name": "Mine Tunnels", "effect": "Create a Treasure token.", "next": ["dark_pool", "fungi_cavern"]},
			"storeroom": {"name": "Storeroom", "effect": "Put a +1/+1 counter on target creature.", "next": ["temple_of_dumathoin"]},
			"dark_pool": {"name": "Dark Pool", "effect": "Each opponent loses 1 life and you gain 1 life.", "next": ["temple_of_dumathoin"]},
			"fungi_cavern": {"name": "Fungi Cavern", "effect": "Target creature gets -4/-0 until end of turn.", "next": ["temple_of_dumathoin"]},
			"temple_of_dumathoin": {"name": "Temple of Dumathoin", "effect": "Draw a card.", "next": []}
		}
	},
	"Dungeon of the Mad Mage": {
		"start": "yawning_portal",
		"rooms": {
			"yawning_portal": {"name": "Yawning Portal", "effect": "You gain 1 life.", "next": ["dungeon_level"]},
			"dungeon_level": {"name": "Dungeon Level", "effect": "Scry 1.", "next": ["goblin_bazaar", "twisted_caverns"]},
			"goblin_bazaar": {"name": "Goblin Bazaar", "effect": "Create a Treasure token.", "next": ["lost_level"]},
			"twisted_caverns": {"name": "Twisted Caverns", "effect": "Target creature can't attack until your next turn.", "next": ["lost_level"]},
			"lost_level": {"name": "Lost Level", "effect": "Scry 2.", "next": ["runestone_caverns", "muirals_graveyard"]},
			"runestone_caverns": {"name": "Runestone Caverns", "effect": "Exile the top two cards of your library. You may play them until the end of your next turn.", "next": ["deep_mines"]},
			"muirals_graveyard": {"name": "Muiral's Graveyard", "effect": "Create two 1/1 black Skeleton creature tokens.", "next": ["deep_mines"]},
			"deep_mines": {"name": "Deep Mines", "effect": "Scry 3.", "next": ["mad_wizards_lair"]},
			"mad_wizards_lair": {"name": "Mad Wizard's Lair", "effect": "Draw three cards.", "next": []}
		}
	},
	"Tomb of Annihilation": {
		"start": "trapped_entry",
		"rooms": {
			"trapped_entry": {"name": "Trapped Entry", "effect": "Each player loses 1 life.", "next": ["veils_of_fear", "oubliette"]},
			"veils_of_fear": {"name": "Veils of Fear", "effect": "Each player loses 2 life unless they discard a card.", "next": ["sandfall_cell"]},
			"oubliette": {"name": "Oubliette", "effect": "Discard a card and sacrifice a creature, an artifact, and a land.", "next": ["cradle_of_the_death_god"]},
			"sandfall_cell": {"name": "Sandfall Cell", "effect": "Each player loses 2 life unless they sacrifice a creature, an artifact, or a land of their choice.", "next": ["cradle_of_the_death_god"]},
			"cradle_of_the_death_god": {"name": "Cradle of the Death God", "effect": "Create The Atropal, a legendary 4/4 black God Horror creature token with deathtouch.", "next": []}
		}
	},
	"Undercity": {
		"start": "secret_entrance",
		"rooms": {
			"secret_entrance": {"name": "Secret Entrance", "effect": "Search your library for a basic land card, reveal it, put it into your hand, then shuffle.", "next": ["forge", "lost_well"]},
			"forge": {"name": "Forge", "effect": "Put two +1/+1 counters on target creature.", "next": ["trap", "arena"]},
			"lost_well": {"name": "Lost Well", "effect": "Scry 2.", "next": ["arena", "stash"]},
			"trap": {"name": "Trap!", "effect": "Target player loses 5 life.", "next": ["archives"]},
			"arena": {"name": "Arena", "effect": "Goad target creature.", "next": ["archives", "catacombs"]},
			"stash": {"name": "Stash", "effect": "Create a Treasure token.", "next": ["catacombs"]},
			"archives": {"name": "Archives", "effect": "Draw a card.", "next": ["throne_of_the_dead_three"]},
			"catacombs": {"name": "Catacombs", "effect": "Create a 4/1 black Skeleton creature token with menace.", "next": ["throne_of_the_dead_three"]},
			"throne_of_the_dead_three": {"name": "Throne of the Dead Three", "effect": "Reveal the top ten cards of your library. Put a creature card from among them onto the battlefield with three +1/+1 counters on it. It gains hexproof until your next turn. Then shuffle.", "next": []}
		}
	}
}

static func get_room_display_name(d_info: Dictionary) -> String:
	var d_name: String = str(d_info.get("name", ""))
	var r_id: String = str(d_info.get("room_id", ""))
	if d_name.is_empty() or not DUNGEONS.has(d_name):
		return ""
	var rooms: Dictionary = DUNGEONS[d_name].get("rooms", {})
	if rooms.has(r_id):
		return str(rooms[r_id].get("name", r_id))
	return "Room %d" % int(d_info.get("room", 1))

static func venture(engine: Node, pid: int, forced_dungeon: String = "") -> void:
	if engine == null: return
	if not ("player_dungeons" in engine): return
	var cur_d: Dictionary = engine.player_dungeons.get(pid, {})
	if cur_d.is_empty():
		if not forced_dungeon.is_empty() and DUNGEONS.has(forced_dungeon):
			_enter_room(engine, pid, forced_dungeon, str(DUNGEONS[forced_dungeon]["start"]))
		elif pid == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
			var d_names: Array[String] = ["Lost Mine of Phandelver", "Dungeon of the Mad Mage", "Tomb of Annihilation"]
			engine.hud_manager.open_choice_popup("CHOOSE A DUNGEON TO ENTER", d_names, func(idx: int):
				var picked := d_names[idx] if (idx >= 0 and idx < d_names.size()) else d_names[0]
				_enter_room(engine, pid, picked, str(DUNGEONS[picked]["start"]))
			)
		else:
			var ai_d := "Lost Mine of Phandelver"
			_enter_room(engine, pid, ai_d, str(DUNGEONS[ai_d]["start"]))
		return

	var d_name: String = str(cur_d.get("name", "Lost Mine of Phandelver"))
	if not DUNGEONS.has(d_name):
		engine.player_dungeons.erase(pid)
		return
	var rooms: Dictionary = DUNGEONS[d_name]["rooms"]
	var cur_rid: String = str(cur_d.get("room_id", ""))
	var next_ids: Array = rooms.get(cur_rid, {}).get("next", [])
	if next_ids.is_empty():
		engine.player_dungeons.erase(pid)
		venture(engine, pid, forced_dungeon)
		return
	if next_ids.size() == 1:
		_enter_room(engine, pid, d_name, str(next_ids[0]))
		return
	if pid == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_choice_popup"):
		var opts: Array[String] = []
		for nid in next_ids:
			var r_dict: Dictionary = rooms.get(str(nid), {})
			opts.append("%s — %s" % [str(r_dict.get("name", nid)), str(r_dict.get("effect", ""))])
		engine.hud_manager.open_choice_popup("VENTURE: %s" % d_name.to_upper(), opts, func(idx: int):
			var chosen_rid := str(next_ids[idx]) if (idx >= 0 and idx < next_ids.size()) else str(next_ids[0])
			_enter_room(engine, pid, d_name, chosen_rid)
		)
	else:
		_enter_room(engine, pid, d_name, str(next_ids[0]))

static func _enter_room(engine: Node, pid: int, d_name: String, room_id: String) -> void:
	if not DUNGEONS.has(d_name): return
	var rooms: Dictionary = DUNGEONS[d_name]["rooms"]
	if not rooms.has(room_id): return
	var r_data: Dictionary = rooms[room_id]
	var r_name: String = str(r_data.get("name", room_id))
	var r_eff: String = str(r_data.get("effect", ""))
	var prev_num: int = int(engine.player_dungeons.get(pid, {}).get("room", 0))
	engine.player_dungeons[pid] = {"name": d_name, "room": prev_num + 1, "room_id": room_id}
	if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
		engine.hud_manager.show_toast("P%d entered %s (%s): %s" % [pid, r_name, d_name, r_eff], Color(0.75, 0.85, 1.0, 1.0))
	if engine.event_ledger:
		engine.event_ledger.log_event(GameEventLedger.EventType.STACK_RESOLVED, {"card_name": "P%d ventured into %s — %s (%s)" % [pid, d_name, r_name, r_eff]})

	if room_id == "throne_of_the_dead_three":
		_resolve_throne_of_the_dead_three(engine, pid)
	elif not r_eff.is_empty():
		var eff_l := r_eff.to_lower()
		if "target" in eff_l:
			var req := OracleParser.extract_target_requirement(eff_l)
			if pid == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("start_generic_targeting") and MagicRules.count_legal_targets(req, pid, engine) > 0:
				engine.hud_manager.start_generic_targeting("%s — %s" % [r_name.to_upper(), req.to_upper()], func(chosen_t):
					AbilityResolver.execute_effect_text(r_eff, null, chosen_t, engine, pid)
				, req, null, r_eff)
			else:
				var ai_t: Variant = engine.ai_controller.pick_ai_target(pid, eff_l) if engine.ai_controller else null
				AbilityResolver.execute_effect_text(r_eff, null, ai_t, engine, pid)
		else:
			AbilityResolver.execute_effect_text(r_eff, null, null, engine, pid)

	if (r_data.get("next", []) as Array).is_empty():
		engine.player_dungeons.erase(pid)
		if "completed_dungeons" in engine:
			engine.completed_dungeons[pid] = int(engine.completed_dungeons.get(pid, 0)) + 1
		if engine.hud_manager and engine.hud_manager.has_method("show_toast"):
			engine.hud_manager.show_toast("P%d completed %s!" % [pid, d_name], Color(0.98, 0.82, 0.35, 1.0))
	if engine.hud_manager and engine.hud_manager.has_method("update_phase_ui"):
		engine.hud_manager.update_phase_ui()

static func _resolve_throne_of_the_dead_three(engine: Node, pid: int) -> void:
	var lib: Array = engine.library_stack if pid == engine.local_player_id else engine.player_libraries.get(pid, [])
	var top10: Array[Node3D] = []
	var c_cands: Array[Node3D] = []
	for i in range(mini(10, lib.size())):
		var c: Node3D = lib[i]
		if is_instance_valid(c):
			top10.append(c)
			if MagicRules.is_creature(c.card_data):
				c_cands.append(c)
	if not c_cands.is_empty():
		if pid == engine.local_player_id and engine.hud_manager and engine.hud_manager.has_method("open_zone_viewer"):
			engine.hud_manager.open_zone_viewer("THRONE OF THE DEAD THREE — PICK A CREATURE", c_cands, pid, func(picked_c: Node3D):
				if is_instance_valid(picked_c):
					engine.put_library_card_onto_battlefield(picked_c, pid, false)
					if picked_c.has_method("modify_counters"): picked_c.modify_counters(3)
					var tmp_k: Array = picked_c.get_meta("temp_granted_keywords") if picked_c.has_meta("temp_granted_keywords") else []
					if not ("hexproof" in tmp_k): tmp_k.append("hexproof")
					picked_c.set_meta("temp_granted_keywords", tmp_k)
					engine.run_state_based_actions()
				engine.zone_manager.shuffle_library()
			)
			return
		else:
			var best_c: Node3D = c_cands[0]
			for cc in c_cands:
				if float(cc.card_data.get("cmc", 0.0)) > float(best_c.card_data.get("cmc", 0.0)):
					best_c = cc
			engine.put_library_card_onto_battlefield(best_c, pid, false)
			if best_c.has_method("modify_counters"): best_c.modify_counters(3)
			var tmp_k2: Array = best_c.get_meta("temp_granted_keywords") if best_c.has_meta("temp_granted_keywords") else []
			if not ("hexproof" in tmp_k2): tmp_k2.append("hexproof")
			best_c.set_meta("temp_granted_keywords", tmp_k2)
			engine.run_state_based_actions()
	if pid == engine.local_player_id:
		engine.zone_manager.shuffle_library()
	else:
		lib.shuffle()
