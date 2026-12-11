class_name NetworkManager
extends Node

signal lobby_updated()
signal connection_status_changed(status_text: String, is_connected: bool)
signal game_action_received(sender_seat: int, action_type: String, payload: Dictionary)
signal match_start_received(seed_val: int, starting_pid: int, seat_decks: Dictionary)

const DEFAULT_PORT: int = 7777
const MAX_SEATS: int = 4
const DEFAULT_RELAY_URL: String = "wss://commander-at-home-relay.tsysman21.workers.dev"
const RELAY_SETTINGS_PATH: String = "user://relay_settings.json"

var engine: Node = null
var enet_peer: ENetMultiplayerPeer = null
var peer_to_seat: Dictionary = {} # peer_id (int) -> seat_id (1..4)
var seat_to_peer: Dictionary = {} # seat_id (1..4) -> peer_id (int)
var seat_decks: Dictionary = {}   # seat_id (1..4) -> Dictionary {deckName, commander, cards}
var seat_cosmetics: Dictionary = {} # seat_id (1..4) -> {sleeve_bytes, playmat_bytes}
var seat_names: Dictionary = {}   # seat_id (1..4) -> String
var seat_yielding: Dictionary = {} # seat_id (1..4) -> bool
var is_hosting: bool = false
var is_in_lobby: bool = false
var ws_peer: WebSocketPeer = null
var is_relay_mode: bool = false
var current_room_code: String = ""
var relay_url: String = DEFAULT_RELAY_URL
var _local_relay_seat: int = 1
var _ws_was_open: bool = false
var local_display_name: String = ""
var _client_uuid: String = ""

func setup(main_engine: Node) -> void:
	engine = main_engine
	var mp := get_tree().get_multiplayer()
	if not mp.peer_connected.is_connected(_on_peer_connected):
		mp.peer_connected.connect(_on_peer_connected)
	if not mp.peer_disconnected.is_connected(_on_peer_disconnected):
		mp.peer_disconnected.connect(_on_peer_disconnected)
	if not mp.connected_to_server.is_connected(_on_connected_to_server):
		mp.connected_to_server.connect(_on_connected_to_server)
	if not mp.connection_failed.is_connected(_on_connection_failed):
		mp.connection_failed.connect(_on_connection_failed)
	if not mp.server_disconnected.is_connected(_on_server_disconnected):
		mp.server_disconnected.connect(_on_server_disconnected)
	_load_relay_settings()

func _load_relay_settings() -> void:
	if FileAccess.file_exists(RELAY_SETTINGS_PATH):
		var f := FileAccess.open(RELAY_SETTINGS_PATH, FileAccess.READ)
		if f:
			var j := JSON.new()
			if j.parse(f.get_as_text()) == OK and j.get_data() is Dictionary:
				var d: Dictionary = j.get_data()
				var u := str(d.get("relay_url", "")).strip_edges()
				if not u.is_empty():
					relay_url = u
				local_display_name = str(d.get("display_name", "")).strip_edges()
				_client_uuid = str(d.get("client_uuid", "")).strip_edges()
	if _client_uuid.is_empty():
		_client_uuid = "%08x%08x" % [randi(), randi()]
		_save_relay_settings()

func _save_relay_settings() -> void:
	var f := FileAccess.open(RELAY_SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"relay_url": relay_url, "display_name": local_display_name, "client_uuid": _client_uuid}))

func set_relay_url(url_str: String) -> void:
	relay_url = url_str.strip_edges().trim_suffix("/")
	_save_relay_settings()

func set_local_display_name(new_name: String) -> void:
	local_display_name = new_name.strip_edges()
	_save_relay_settings()
	if is_network_active():
		var my_seat := get_local_seat_id()
		var shown := local_display_name if not local_display_name.is_empty() else ("Host (Player 1)" if my_seat == 1 else "Player %d" % my_seat)
		seat_names[my_seat] = shown
		if is_relay_mode:
			_ws_send({"type": "set_name", "seat_id": my_seat, "name": shown, "include_self": false})
		lobby_updated.emit()

func get_relay_url() -> String:
	return relay_url

func generate_room_code() -> String:
	var alphabet := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
	var code := ""
	for _i in range(4):
		code += alphabet[randi() % alphabet.length()]
	return code

func _normalize_ws_base_url(raw_url: String) -> String:
	var u := raw_url.strip_edges().trim_suffix("/")
	if u.begins_with("https://"):
		u = "wss://" + u.substr(8)
	elif u.begins_with("http://"):
		u = "ws://" + u.substr(7)
	elif not u.is_empty() and not u.begins_with("ws://") and not u.begins_with("wss://"):
		u = "wss://" + u
	return u

func host_room(custom_url: String = "") -> Error:
	disconnect_game()
	if not custom_url.strip_edges().is_empty():
		set_relay_url(custom_url)
	var base_u := _normalize_ws_base_url(relay_url)
	if base_u.is_empty():
		connection_status_changed.emit("Enter your Relay URL first!", false)
		return ERR_INVALID_PARAMETER
	var code := generate_room_code()
	return _connect_ws_room(code, base_u, true)

func join_room(room_code: String, custom_url: String = "") -> Error:
	disconnect_game()
	if not custom_url.strip_edges().is_empty():
		set_relay_url(custom_url)
	var base_u := _normalize_ws_base_url(relay_url)
	if base_u.is_empty():
		connection_status_changed.emit("Enter your Relay URL first!", false)
		return ERR_INVALID_PARAMETER
	var clean_code := room_code.strip_edges().to_upper()
	if clean_code.length() < 4:
		connection_status_changed.emit("Enter a 4-character Room Code!", false)
		return ERR_INVALID_PARAMETER
	return _connect_ws_room(clean_code, base_u, false)

func _connect_ws_room(code: String, base_u: String, as_host: bool) -> Error:
	ws_peer = WebSocketPeer.new()
	ws_peer.inbound_buffer_size = 4 * 1024 * 1024
	ws_peer.outbound_buffer_size = 4 * 1024 * 1024
	var role_q := "host" if as_host else "join"
	var cid := _client_uuid if not _client_uuid.is_empty() else "anon"
	var full_url := "%s/room/%s?role=%s&client_id=%s" % [base_u, code, role_q, cid.uri_encode()]
	var err := ws_peer.connect_to_url(full_url)
	if err != OK:
		ws_peer = null
		connection_status_changed.emit("Relay connect failed (Error %d)" % err, false)
		return err
	is_relay_mode = true
	is_hosting = as_host
	is_in_lobby = true
	current_room_code = code
	_local_relay_seat = 1 if as_host else -1
	_ws_was_open = false
	connection_status_changed.emit(("Opening Room %s..." if as_host else "Joining Room %s...") % code, false)
	return OK

func _ws_send(dict_msg: Dictionary) -> void:
	if not is_relay_mode or ws_peer == null:
		return
	if ws_peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	ws_peer.send_text(JSON.stringify(dict_msg))

func _process(_delta: float) -> void:
	if not is_relay_mode or ws_peer == null:
		return
	ws_peer.poll()
	var state := ws_peer.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		_ws_was_open = true
		while ws_peer.get_available_packet_count() > 0:
			var pkt := ws_peer.get_packet().get_string_from_utf8()
			var j := JSON.new()
			if j.parse(pkt) == OK and j.get_data() is Dictionary:
				_handle_ws_message(j.get_data() as Dictionary)
	elif state == WebSocketPeer.STATE_CLOSED:
		var was_open := _ws_was_open
		var room_c := current_room_code
		disconnect_game()
		connection_status_changed.emit(("Room %s closed" % room_c) if was_open else ("Could not join Room %s" % room_c), false)

func _to_int_key_dict(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d.keys():
		var ik: int = int(str(k).to_int()) if str(k).is_valid_int() else int(k)
		out[ik] = d[k]
	return out

func _handle_ws_message(msg: Dictionary) -> void:
	var mtype := str(msg.get("type", ""))
	match mtype:
		"welcome":
			_local_relay_seat = int(msg.get("seat", 1))
			is_hosting = bool(msg.get("is_host", false))
			if engine:
				engine.local_player_id = _local_relay_seat
			var my_lbl := local_display_name if not local_display_name.is_empty() else ("Host (Player 1)" if is_hosting else "Player %d" % _local_relay_seat)
			_ws_send({"type": "set_name", "seat_id": _local_relay_seat, "name": my_lbl, "include_self": false})
			if is_hosting:
				peer_to_seat = {1: 1}
				seat_to_peer = {1: 1}
				seat_names = {1: my_lbl}
				seat_decks.clear()
				connection_status_changed.emit("Room %s Ready (Seat 1)" % current_room_code, true)
				lobby_updated.emit()
			else:
				connection_status_changed.emit("Joined Room %s (Seat %d)" % [current_room_code, _local_relay_seat], true)
				lobby_updated.emit()
		"peer_joined":
			if not is_hosting: return
			var new_seat := int(msg.get("seat", -1))
			if new_seat < 2 or new_seat > 4: return
			peer_to_seat[new_seat] = new_seat
			seat_to_peer[new_seat] = new_seat
			seat_names[new_seat] = "Player %d" % new_seat
			_ws_send({"type": "sync_lobby", "p2s": peer_to_seat, "s2p": seat_to_peer, "s_names": seat_names, "include_self": false})
			for s_k in seat_decks.keys():
				_ws_send({"type": "submit_deck", "target_seat": new_seat, "seat_id": int(s_k), "deck": seat_decks[s_k]})
			for s_k in seat_cosmetics.keys():
				var cd: Dictionary = seat_cosmetics[s_k]
				_ws_send({
					"type": "submit_cosmetics",
					"target_seat": new_seat,
					"seat_id": int(s_k),
					"s_b64": Marshalls.raw_to_base64(cd.get("sleeve_bytes", PackedByteArray())),
					"p_b64": Marshalls.raw_to_base64(cd.get("playmat_bytes", PackedByteArray()))
				})
			lobby_updated.emit()
		"peer_left":
			var left_seat := int(msg.get("seat", -1))
			peer_to_seat.erase(left_seat)
			seat_to_peer.erase(left_seat)
			seat_names.erase(left_seat)
			seat_decks.erase(left_seat)
			seat_yielding.erase(left_seat)
			if is_hosting:
				_ws_send({"type": "sync_lobby", "p2s": peer_to_seat, "s2p": seat_to_peer, "s_names": seat_names, "include_self": false})
			if not is_in_lobby and engine and engine.hud_manager and engine.hud_manager.has_method("show_toast"):
				engine.hud_manager.show_toast("Player %d disconnected — AI taking over Seat %d" % [left_seat, left_seat], Color(0.95, 0.72, 0.35, 1.0))
				if engine.has_method("resume_gameplay_after_decision"):
					engine.call_deferred("resume_gameplay_after_decision")
			lobby_updated.emit()
		"host_left":
			disconnect_game()
			connection_status_changed.emit("Host disconnected", false)
			if engine and engine.hud_manager and engine.hud_manager.has_method("show_toast"):
				engine.hud_manager.show_toast("Disconnected from Host — switched to offline mode", Color(0.95, 0.45, 0.35, 1.0))
		"sync_lobby":
			var p2s_raw: Dictionary = msg.get("p2s", {})
			var s2p_raw: Dictionary = msg.get("s2p", {})
			var sn_raw: Dictionary = msg.get("s_names", {})
			peer_to_seat = _to_int_key_dict(p2s_raw)
			seat_to_peer = _to_int_key_dict(s2p_raw)
			seat_names = _to_int_key_dict(sn_raw)
			for k in peer_to_seat.keys(): peer_to_seat[k] = int(peer_to_seat[k])
			for k in seat_to_peer.keys(): seat_to_peer[k] = int(seat_to_peer[k])
			var my_seat := get_local_seat_id()
			if engine: engine.local_player_id = my_seat
			connection_status_changed.emit("Room %s — Seat %d (%d/4 Humans)" % [current_room_code, my_seat, seat_to_peer.size()], true)
			lobby_updated.emit()
		"submit_deck":
			var s_id := int(msg.get("seat_id", msg.get("sender_seat", 1)))
			seat_decks[s_id] = msg.get("deck", {})
			lobby_updated.emit()
		"submit_cosmetics":
			var s_id := int(msg.get("seat_id", msg.get("sender_seat", 1)))
			var s_b := Marshalls.base64_to_raw(str(msg.get("s_b64", "")))
			var p_b := Marshalls.base64_to_raw(str(msg.get("p_b64", "")))
			seat_cosmetics[s_id] = {"sleeve_bytes": s_b, "playmat_bytes": p_b, "sleeve_hash": hash(s_b), "playmat_hash": hash(p_b)}
			lobby_updated.emit()
		"start_match":
			var rng_seed := int(msg.get("seed_val", 1))
			var starting_pid := int(msg.get("starting_pid", 1))
			var decks_dict := _to_int_key_dict(msg.get("seat_decks", {}))
			seed(rng_seed)
			seat_decks = decks_dict.duplicate(true)
			match_start_received.emit(rng_seed, starting_pid, seat_decks)
		"set_name":
			var sn_seat := int(msg.get("seat_id", msg.get("sender_seat", 1)))
			var sn_txt := str(msg.get("name", "")).strip_edges()
			if not sn_txt.is_empty():
				seat_names[sn_seat] = sn_txt
				if is_hosting:
					_ws_send({"type": "sync_lobby", "p2s": peer_to_seat, "s2p": seat_to_peer, "s_names": seat_names, "include_self": false})
				lobby_updated.emit()
		"peer_rejoined":
			var rj_seat := int(msg.get("seat", -1))
			if rj_seat >= 1 and rj_seat <= 4:
				peer_to_seat[rj_seat] = rj_seat
				seat_to_peer[rj_seat] = rj_seat
				if is_hosting:
					_ws_send({"type": "sync_lobby", "p2s": peer_to_seat, "s2p": seat_to_peer, "s_names": seat_names, "include_self": false})
				if engine and engine.hud_manager and engine.hud_manager.has_method("show_toast"):
					engine.hud_manager.show_toast("Seat %d reconnected!" % rj_seat, Color(0.55, 0.92, 0.65, 1.0))
				lobby_updated.emit()
		"game_action":
			var sender_s := int(msg.get("sender_seat", 1))
			var act_t := str(msg.get("action_type", ""))
			var pay: Dictionary = msg.get("payload", {})
			game_action_received.emit(sender_s, act_t, pay)

func is_network_active() -> bool:
	if not is_inside_tree():
		return false
	if is_relay_mode:
		return ws_peer != null and ws_peer.get_ready_state() == WebSocketPeer.STATE_OPEN
	var mp := get_tree().get_multiplayer()
	return mp != null and mp.has_multiplayer_peer() and enet_peer != null and enet_peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED

func get_local_seat_id() -> int:
	if not is_network_active():
		return 1
	if is_relay_mode:
		return _local_relay_seat if _local_relay_seat > 0 else 1
	var my_peer_id: int = get_tree().get_multiplayer().get_unique_id()
	return int(peer_to_seat.get(my_peer_id, 1))

func is_seat_human(seat_id: int) -> bool:
	if not is_network_active():
		return seat_id == (engine.local_player_id if engine else 1)
	return seat_to_peer.has(seat_id)

func get_local_lan_ip() -> String:
	var candidates: Array[String] = []
	for ip in IP.get_local_addresses():
		if "." in ip and not ip.begins_with("127.") and not ip.begins_with("169.254."):
			candidates.append(ip)
	for c in candidates:
		if c.begins_with("192.168."):
			return c
	for c in candidates:
		if c.begins_with("10."):
			return c
	return candidates[0] if not candidates.is_empty() else "127.0.0.1"

func host_game(port: int = DEFAULT_PORT) -> Error:
	disconnect_game()
	enet_peer = ENetMultiplayerPeer.new()
	enet_peer.set_bind_ip("0.0.0.0")
	var err := enet_peer.create_server(port, MAX_SEATS - 1)
	if err != OK:
		enet_peer = null
		connection_status_changed.emit("Host failed (Error %d)" % err, false)
		return err
	get_tree().get_multiplayer().multiplayer_peer = enet_peer
	is_hosting = true
	is_in_lobby = true
	peer_to_seat = {1: 1}
	seat_to_peer = {1: 1}
	seat_names = {1: "Host (Player 1)"}
	seat_decks.clear()
	connection_status_changed.emit("Hosting on %s:%d (Seat 1)" % [get_local_lan_ip(), port], true)
	lobby_updated.emit()
	return OK

func join_game(ip: String, port: int = DEFAULT_PORT) -> Error:
	disconnect_game()
	var clean_ip := ip.strip_edges()
	var target_port := clampi(port, 1, 65535)
	if ":" in clean_ip and not clean_ip.begins_with("["):
		var parts := clean_ip.split(":")
		clean_ip = parts[0].strip_edges()
		if parts.size() > 1 and parts[1].strip_edges().is_valid_int():
			target_port = clampi(parts[1].strip_edges().to_int(), 1, 65535)
	if clean_ip.is_empty():
		clean_ip = "127.0.0.1"
	enet_peer = ENetMultiplayerPeer.new()
	var err := enet_peer.create_client(clean_ip, target_port)
	if err != OK:
		enet_peer = null
		var hint := " (check IP, Android INTERNET perm, or Firewall UDP %d)" % target_port if err == ERR_CANT_CREATE else ""
		connection_status_changed.emit("Join failed (Error %d)%s" % [err, hint], false)
		return err
	port = target_port
	get_tree().get_multiplayer().multiplayer_peer = enet_peer
	is_hosting = false
	is_in_lobby = true
	connection_status_changed.emit("Connecting to %s:%d..." % [clean_ip, target_port], false)
	return OK

func disconnect_game() -> void:
	is_hosting = false
	is_in_lobby = false
	is_relay_mode = false
	current_room_code = ""
	_local_relay_seat = 1
	_ws_was_open = false
	if ws_peer:
		ws_peer.close()
		ws_peer = null
	peer_to_seat.clear()
	seat_to_peer.clear()
	seat_decks.clear()
	seat_cosmetics.clear()
	seat_names.clear()
	seat_yielding.clear()
	var mp := get_tree().get_multiplayer()
	if mp and mp.has_multiplayer_peer():
		mp.multiplayer_peer = null
	if enet_peer:
		enet_peer.close()
		enet_peer = null
	connection_status_changed.emit("Offline (Solo / AI Mode)", false)
	lobby_updated.emit()

func _on_peer_connected(peer_id: int) -> void:
	if not is_hosting:
		return
	if enet_peer:
		var p_peer := enet_peer.get_peer(peer_id)
		if p_peer:
			p_peer.set_timeout(0, 5000, 30000)
	var assigned_seat := -1
	for s in [1, 2, 3, 4]:
		if not seat_to_peer.has(s):
			assigned_seat = s
			break
	if assigned_seat == -1:
		return
	peer_to_seat[peer_id] = assigned_seat
	seat_to_peer[assigned_seat] = peer_id
	seat_names[assigned_seat] = "Player %d (Peer %d)" % [assigned_seat, peer_id]
	_sync_lobby_state.rpc(peer_to_seat, seat_to_peer, seat_names)
	for s_k in seat_decks.keys():
		_rpc_submit_deck.rpc_id(peer_id, int(s_k), seat_decks[s_k])
	for s_k in seat_cosmetics.keys():
		var cd: Dictionary = seat_cosmetics[s_k]
		_rpc_submit_cosmetics.rpc_id(peer_id, int(s_k), cd.get("sleeve_bytes", PackedByteArray()), cd.get("playmat_bytes", PackedByteArray()))
	lobby_updated.emit()

func _on_peer_disconnected(peer_id: int) -> void:
	if not is_hosting:
		return
	if peer_to_seat.has(peer_id):
		var seat_id: int = int(peer_to_seat[peer_id])
		peer_to_seat.erase(peer_id)
		seat_to_peer.erase(seat_id)
		seat_names.erase(seat_id)
		seat_decks.erase(seat_id)
		seat_yielding.erase(seat_id)
		_sync_lobby_state.rpc(peer_to_seat, seat_to_peer, seat_names)
		if not is_in_lobby:
			_rpc_peer_dropped.rpc(seat_id)
			if engine and engine.has_method("resume_gameplay_after_decision"):
				engine.call_deferred("resume_gameplay_after_decision")
		lobby_updated.emit()

@rpc("authority", "call_local", "reliable")
func _rpc_peer_dropped(seat_id: int) -> void:
	if engine and engine.hud_manager and engine.hud_manager.has_method("show_toast"):
		engine.hud_manager.show_toast("Player %d disconnected — AI taking over Seat %d" % [seat_id, seat_id], Color(0.95, 0.72, 0.35, 1.0))

func _on_connected_to_server() -> void:
	var my_id := get_tree().get_multiplayer().get_unique_id()
	connection_status_changed.emit("Connected (Peer %d)" % my_id, true)
	lobby_updated.emit()

func _on_connection_failed() -> void:
	disconnect_game()
	connection_status_changed.emit("Connection failed", false)

func _on_server_disconnected() -> void:
	disconnect_game()
	connection_status_changed.emit("Host disconnected", false)
	if engine and engine.hud_manager and engine.hud_manager.has_method("show_toast"):
		engine.hud_manager.show_toast("Disconnected from Host — switched to offline mode", Color(0.95, 0.45, 0.35, 1.0))

@rpc("authority", "call_local", "reliable")
func _sync_lobby_state(p2s: Dictionary, s2p: Dictionary, s_names: Dictionary) -> void:
	peer_to_seat = p2s.duplicate(true)
	seat_to_peer = s2p.duplicate(true)
	seat_names = s_names.duplicate(true)
	var my_seat := get_local_seat_id()
	if engine:
		engine.local_player_id = my_seat
	connection_status_changed.emit("Connected as Seat %d (%d/4 Humans)" % [my_seat, seat_to_peer.size()], true)
	lobby_updated.emit()

func submit_local_deck(deck_payload: Dictionary) -> void:
	if not is_network_active():
		return
	var my_seat := get_local_seat_id()
	if is_relay_mode:
		seat_decks[my_seat] = deck_payload
		_ws_send({"type": "submit_deck", "seat_id": my_seat, "deck": deck_payload, "include_self": false})
		lobby_updated.emit()
		return
	_rpc_submit_deck.rpc(my_seat, deck_payload)

@rpc("any_peer", "call_local", "reliable")
func _rpc_submit_deck(seat_id: int, deck_payload: Dictionary) -> void:
	var sender_id: int = multiplayer.get_remote_sender_id()
	if is_hosting and sender_id != 0 and sender_id != 1 and peer_to_seat.has(sender_id):
		seat_id = int(peer_to_seat[sender_id])
	seat_decks[seat_id] = deck_payload
	lobby_updated.emit()

var _cosmetic_encode_cache: Dictionary = {}

func _encode_image_bytes(file_path: String, max_dim: int = 512) -> PackedByteArray:
	if file_path.is_empty() or not FileAccess.file_exists(file_path):
		return PackedByteArray()
	var c_key := "%s|%d" % [file_path, max_dim]
	if _cosmetic_encode_cache.has(c_key):
		return _cosmetic_encode_cache[c_key]
	var img := Image.load_from_file(file_path)
	if not img or img.is_empty():
		return PackedByteArray()
	if img.get_width() > max_dim or img.get_height() > max_dim:
		var scale := float(max_dim) / float(maxi(img.get_width(), img.get_height()))
		img.resize(maxi(1, int(round(img.get_width() * scale))), maxi(1, int(round(img.get_height() * scale))), Image.INTERPOLATE_BILINEAR)
	var buf := img.save_webp_to_buffer(false, 0.80)
	if buf.is_empty():
		buf = img.save_jpg_to_buffer(0.82)
	_cosmetic_encode_cache[c_key] = buf
	return buf

func submit_local_cosmetics(sleeve_path: String, playmat_path: String) -> void:
	if not is_network_active():
		return
	var my_seat := get_local_seat_id()
	var s_bytes := _encode_image_bytes(sleeve_path, 512)
	var p_bytes := _encode_image_bytes(playmat_path, 1024)
	var prev: Dictionary = seat_cosmetics.get(my_seat, {})
	if prev.get("sleeve_hash", 0) == hash(s_bytes) and prev.get("playmat_hash", 0) == hash(p_bytes) and not prev.is_empty():
		return
	if is_relay_mode:
		seat_cosmetics[my_seat] = {"sleeve_bytes": s_bytes, "playmat_bytes": p_bytes, "sleeve_hash": hash(s_bytes), "playmat_hash": hash(p_bytes)}
		_ws_send({"type": "submit_cosmetics", "seat_id": my_seat, "s_b64": Marshalls.raw_to_base64(s_bytes), "p_b64": Marshalls.raw_to_base64(p_bytes), "include_self": false})
		lobby_updated.emit()
		return
	_rpc_submit_cosmetics.rpc(my_seat, s_bytes, p_bytes)

@rpc("any_peer", "call_local", "reliable")
func _rpc_submit_cosmetics(seat_id: int, sleeve_bytes: PackedByteArray, playmat_bytes: PackedByteArray) -> void:
	var sender_id: int = multiplayer.get_remote_sender_id()
	if is_hosting and sender_id != 0 and sender_id != 1 and peer_to_seat.has(sender_id):
		seat_id = int(peer_to_seat[sender_id])
	seat_cosmetics[seat_id] = {"sleeve_bytes": sleeve_bytes, "playmat_bytes": playmat_bytes, "sleeve_hash": hash(sleeve_bytes), "playmat_hash": hash(playmat_bytes)}
	lobby_updated.emit()

func host_start_network_match(starting_pid: int, all_seat_decks: Dictionary) -> void:
	if not is_network_active() or not is_hosting:
		return
	var rng_seed := randi()
	if is_relay_mode:
		_ws_send({"type": "start_match", "seed_val": rng_seed, "starting_pid": starting_pid, "seat_decks": all_seat_decks, "include_self": true})
		return
	_rpc_start_match.rpc(rng_seed, starting_pid, all_seat_decks)

@rpc("authority", "call_local", "reliable")
func _rpc_start_match(rng_seed: int, starting_pid: int, all_seat_decks: Dictionary) -> void:
	seed(rng_seed)
	seat_decks = all_seat_decks.duplicate(true)
	match_start_received.emit(rng_seed, starting_pid, seat_decks)

func dispatch_game_action(action_type: String, payload: Dictionary = {}) -> void:
	if not is_network_active():
		return
	var my_seat := get_local_seat_id()
	if is_relay_mode:
		_ws_send({"type": "game_action", "sender_seat": my_seat, "action_type": action_type, "payload": payload, "include_self": false})
		return
	_rpc_game_action.rpc(my_seat, action_type, payload)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_game_action(sender_seat: int, action_type: String, payload: Dictionary) -> void:
	game_action_received.emit(sender_seat, action_type, payload)

static func compute_state_checksum(eng: Node) -> int:
	if not eng: return 0
	var h: int = 17
	if eng.get("turn_manager"):
		h = h * 31 + int(eng.turn_manager.turn_number)
		h = h * 31 + int(eng.turn_manager.current_turn_phase)
		h = h * 31 + int(eng.turn_manager.active_player_id)
		h = h * 31 + int(eng.turn_manager.priority_player_id)
	for pid in [1, 2, 3, 4]:
		h = h * 31 + int(eng.player_life.get(pid, 0))
		h = h * 31 + (1 if eng.has_method("is_player_eliminated") and eng.is_player_eliminated(pid) else 0)
	h = h * 31 + eng.battlefield_lands.size() + eng.battlefield_non_lands.size() * 7
	h = h * 31 + eng.active_stack.size() * 13 + eng.exile_stack.size() * 19
	return abs(h)
