class_name SoundManager
extends Node

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 8

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
var _muted: bool = false
var _last_stack_size: int = 0
var master_volume: float = 0.85
var sfx_volume: float = 0.85
var music_volume: float = 0.75

const GAME_MUSIC_TRACKS: Array[String] = [
	"res://lofi-music.mp3",
	"res://elegant-music.mp3",
	"res://jazz-music.mp3",
	"res://soul-music.mp3",
	"res://abstract-music.mp3",
	"res://study-music.mp3"
]
const MENU_MUSIC_TRACK := "res://mental-pressure.mp3"
const CROSSFADE_SEC: float = 3.5

var _music_decks: Array[AudioStreamPlayer] = []
var _deck_gains: Array[float] = [0.0, 0.0]
var _deck_targets: Array[float] = [0.0, 0.0]
var _deck_fade_rates: Array[float] = [1.0, 1.0]
var _active_deck: int = 0
var _menu_music_active: bool = false
var _game_playlist_active: bool = false
var _playlist_bag: Array[String] = []
var _last_track_path: String = ""
var _crossfade_triggered: bool = false
var music_mode: String = "random" # "random" or "repeat_one"
var selected_music_track: String = "res://lofi-music.mp3"
const AUDIO_SETTINGS_PATH := "user://audio_settings.json"

func _ready() -> void:
	name = "SoundManager"
	_load_audio_settings()
	_bake_all_streams()
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for di in range(2):
		var mp := AudioStreamPlayer.new()
		mp.name = "MusicDeck%d" % di
		add_child(mp)
		_music_decks.append(mp)
		var deck_idx := di
		mp.finished.connect(func(): _on_music_deck_finished(deck_idx))
	_apply_volumes()

	var eb := get_node_or_null("/root/EventBus")
	if eb:
		if eb.has_signal("sfx_requested") and not eb.sfx_requested.is_connected(play_sfx):
			eb.sfx_requested.connect(play_sfx)
		if eb.has_signal("damage_dealt") and not eb.damage_dealt.is_connected(_on_damage_dealt):
			eb.damage_dealt.connect(_on_damage_dealt)
		if eb.has_signal("card_entered_battlefield") and not eb.card_entered_battlefield.is_connected(_on_etb):
			eb.card_entered_battlefield.connect(_on_etb)
		if eb.has_signal("card_died") and not eb.card_died.is_connected(_on_card_died):
			eb.card_died.connect(_on_card_died)
		if eb.has_signal("turn_changed") and not eb.turn_changed.is_connected(_on_turn_changed):
			eb.turn_changed.connect(_on_turn_changed)
		if eb.has_signal("life_total_changed") and not eb.life_total_changed.is_connected(_on_life_changed):
			eb.life_total_changed.connect(_on_life_changed)
		if eb.has_signal("combat_declared") and not eb.combat_declared.is_connected(_on_combat_declared):
			eb.combat_declared.connect(_on_combat_declared)
		if eb.has_signal("blocker_declared") and not eb.blocker_declared.is_connected(_on_blocker_declared):
			eb.blocker_declared.connect(_on_blocker_declared)
		if eb.has_signal("stack_changed") and not eb.stack_changed.is_connected(_on_stack_changed):
			eb.stack_changed.connect(_on_stack_changed)
		if eb.has_signal("phase_changed") and not eb.phase_changed.is_connected(_on_phase_changed):
			eb.phase_changed.connect(_on_phase_changed)

func _on_damage_dealt(_source: Node3D, target: Variant, amount: int) -> void:
	if amount <= 0: return
	play_sfx("hit")
	if target is Node3D and is_instance_valid(target) and target.has_method("play_damage_flash"):
		target.play_damage_flash()

func _on_etb(card: Node3D, _zone_from: String) -> void:
	if card and is_instance_valid(card) and "card_data" in card:
		if card.has_meta("is_commander") and bool(card.get_meta("is_commander")):
			play_sfx("commander_etb")
		elif MagicRules.is_land(card.card_data):
			play_sfx("land")

func _on_phase_changed(new_phase: int) -> void:
	if new_phase == 4: # COMBAT_DECLARE_ATTACKERS
		play_sfx("declare_attackers")
	else:
		play_sfx("phase_tick")

func _on_card_died(_card: Node3D) -> void:
	play_sfx("die")

func _on_turn_changed(_active_pid: int, _turn_num: int) -> void:
	play_sfx("turn")

func _on_life_changed(_pid: int, _new_total: int, amount: int) -> void:
	if amount > 0: play_sfx("life_gain")
	elif amount < 0: play_sfx("life_loss")

func _on_combat_declared(_attacker: Node3D, _target_pid: int) -> void:
	play_sfx("attack")

func _on_blocker_declared(_blocker: Node3D, _attacker: Node3D) -> void:
	play_sfx("block")

func _on_stack_changed(stack_size: int) -> void:
	if stack_size > _last_stack_size:
		play_sfx("cast")
	_last_stack_size = stack_size

func _load_audio_settings() -> void:
	if FileAccess.file_exists(AUDIO_SETTINGS_PATH):
		var f := FileAccess.open(AUDIO_SETTINGS_PATH, FileAccess.READ)
		if f:
			var j := JSON.new()
			if j.parse(f.get_as_text()) == OK and j.get_data() is Dictionary:
				var d: Dictionary = j.get_data()
				master_volume = clampf(float(d.get("master_volume", 0.85)), 0.0, 1.0)
				sfx_volume = clampf(float(d.get("sfx_volume", 0.85)), 0.0, 1.0)
				music_volume = clampf(float(d.get("music_volume", 0.75)), 0.0, 1.0)
				_muted = bool(d.get("muted", false))
				var m_mode: String = str(d.get("music_mode", "random"))
				music_mode = m_mode if (m_mode == "random" or m_mode == "repeat_one") else "random"
				var sel_t: String = str(d.get("selected_music_track", GAME_MUSIC_TRACKS[0]))
				selected_music_track = sel_t if sel_t in GAME_MUSIC_TRACKS else GAME_MUSIC_TRACKS[0]

func _save_audio_settings() -> void:
	var f := FileAccess.open(AUDIO_SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({
			"master_volume": master_volume,
			"sfx_volume": sfx_volume,
			"music_volume": music_volume,
			"muted": _muted,
			"music_mode": music_mode,
			"selected_music_track": selected_music_track
		}))

func _get_deck_db(gain: float) -> float:
	var combined_m: float = master_volume * music_volume * clampf(gain, 0.0, 1.0)
	return -80.0 if (_muted or combined_m <= 0.0005) else linear_to_db(combined_m) - 6.0

func _apply_volumes() -> void:
	var combined: float = master_volume * sfx_volume
	var db: float = -80.0 if (_muted or combined <= 0.001) else linear_to_db(combined) - 4.0
	for p in _players:
		if is_instance_valid(p):
			p.volume_db = db
	for di in range(_music_decks.size()):
		if is_instance_valid(_music_decks[di]):
			_music_decks[di].volume_db = _get_deck_db(_deck_gains[di])

func _process(delta: float) -> void:
	if _music_decks.size() < 2: return
	# Cap frame step so synchronous loading spikes never snap-cut a fade
	var dt := minf(delta, 0.05)
	for di in range(2):
		var mp := _music_decks[di]
		if not is_instance_valid(mp): continue
		var g := _deck_gains[di]
		var tgt := _deck_targets[di]
		if not is_equal_approx(g, tgt):
			var step := _deck_fade_rates[di] * dt
			if g < tgt:
				g = minf(tgt, g + step)
			else:
				g = maxf(tgt, g - step)
			_deck_gains[di] = g
			mp.volume_db = _get_deck_db(g)
			if tgt <= 0.0 and g <= 0.0005 and mp.playing:
				mp.stop()
		elif mp.playing:
			mp.volume_db = _get_deck_db(g)

	if _game_playlist_active and music_mode != "repeat_one" and not _crossfade_triggered:
		var act := _music_decks[_active_deck]
		if is_instance_valid(act) and act.playing and act.stream != null:
			var length_sec := act.stream.get_length()
			if length_sec > CROSSFADE_SEC * 2.0:
				var pos := act.get_playback_position()
				if pos >= length_sec - CROSSFADE_SEC:
					_crossfade_triggered = true
					_crossfade_to_next_game_track(CROSSFADE_SEC)

func _on_music_deck_finished(deck_idx: int) -> void:
	if deck_idx != _active_deck: return
	if _menu_music_active:
		var mp := _music_decks[deck_idx]
		if is_instance_valid(mp) and mp.stream != null:
			mp.play()
	elif _game_playlist_active:
		if music_mode == "repeat_one":
			var mp_r := _music_decks[deck_idx]
			if is_instance_valid(mp_r) and mp_r.stream != null:
				mp_r.play()
		elif not _crossfade_triggered:
			_crossfade_triggered = true
			_crossfade_to_next_game_track(2.5)

func set_music_volume(val: float) -> void:
	music_volume = clampf(val, 0.0, 1.0)
	_apply_volumes()
	_save_audio_settings()

func _load_audio_stream(track_path: String, should_loop: bool) -> AudioStream:
	if not ResourceLoader.exists(track_path):
		return null
	var stream := ResourceLoader.load(track_path)
	if stream is AudioStream:
		if "loop" in stream:
			stream.set("loop", should_loop)
		return stream
	return null

func play_menu_music(track_path: String = MENU_MUSIC_TRACK) -> void:
	if DisplayServer.get_name() == "headless": return
	if _music_decks.size() < 2: return
	_game_playlist_active = false
	_menu_music_active = true
	_crossfade_triggered = false
	var act := _music_decks[_active_deck]
	if is_instance_valid(act) and act.playing and act.stream != null and act.stream.resource_path == track_path:
		_deck_targets[_active_deck] = 1.0
		_deck_fade_rates[_active_deck] = 1.0
		return
	var stream := _load_audio_stream(track_path, true)
	if stream == null: return
	var other := 1 - _active_deck
	if is_instance_valid(_music_decks[other]) and _music_decks[other].playing:
		_deck_targets[other] = 0.0
		_deck_fade_rates[other] = 1.0 / 1.5
	act.stream = stream
	_deck_gains[_active_deck] = 0.0
	_deck_targets[_active_deck] = 1.0
	_deck_fade_rates[_active_deck] = 1.0 / 1.0
	act.volume_db = _get_deck_db(0.0)
	act.play()

func stop_menu_music(fade_sec: float = 2.2) -> void:
	_menu_music_active = false
	if _game_playlist_active: return
	if _music_decks.size() < 2: return
	var rate := 1.0 / maxf(0.1, fade_sec)
	for di in range(2):
		if is_instance_valid(_music_decks[di]) and _music_decks[di].playing:
			_deck_targets[di] = 0.0
			_deck_fade_rates[di] = rate

static func get_track_display_name(track_path: String) -> String:
	var base: String = track_path.get_file().get_basename()
	if base.ends_with("-music"):
		base = base.substr(0, base.length() - 6)
	base = base.replace("-", " ").replace("_", " ").strip_edges()
	return base.capitalize() if not base.is_empty() else track_path

func get_music_tracks() -> Array[String]:
	return GAME_MUSIC_TRACKS

func set_music_mode(mode: String) -> void:
	var next_mode: String = "repeat_one" if mode == "repeat_one" else "random"
	if music_mode == next_mode: return
	music_mode = next_mode
	_save_audio_settings()
	if _game_playlist_active and _music_decks.size() >= 2:
		var act := _music_decks[_active_deck]
		if music_mode == "repeat_one":
			var target_path: String = selected_music_track if selected_music_track in GAME_MUSIC_TRACKS else GAME_MUSIC_TRACKS[0]
			if is_instance_valid(act) and act.playing and act.stream != null and act.stream.resource_path == target_path:
				if "loop" in act.stream:
					act.stream.set("loop", true)
			else:
				_crossfade_to_next_game_track(1.2)
		else:
			if is_instance_valid(act) and act.stream != null and "loop" in act.stream:
				act.stream.set("loop", false)

func set_selected_music_track(track_path: String) -> void:
	if not (track_path in GAME_MUSIC_TRACKS): return
	if selected_music_track == track_path: return
	selected_music_track = track_path
	_save_audio_settings()
	if _game_playlist_active and music_mode == "repeat_one" and _music_decks.size() >= 2:
		var act := _music_decks[_active_deck]
		if not (is_instance_valid(act) and act.playing and act.stream != null and act.stream.resource_path == selected_music_track):
			_crossfade_to_next_game_track(1.2)

func _pick_next_game_track() -> String:
	if music_mode == "repeat_one":
		var target_path: String = selected_music_track if selected_music_track in GAME_MUSIC_TRACKS else GAME_MUSIC_TRACKS[0]
		if ResourceLoader.exists(target_path):
			_last_track_path = target_path
			return target_path
	if _playlist_bag.is_empty():
		for t in GAME_MUSIC_TRACKS:
			if ResourceLoader.exists(t):
				_playlist_bag.append(t)
		_playlist_bag.shuffle()
		if _playlist_bag.size() > 1 and _playlist_bag[0] == _last_track_path:
			var first := _playlist_bag[0]
			_playlist_bag.remove_at(0)
			_playlist_bag.append(first)
	if _playlist_bag.is_empty():
		return ""
	var nxt: String = _playlist_bag[0]
	_playlist_bag.remove_at(0)
	_last_track_path = nxt
	return nxt

func _crossfade_to_next_game_track(fade_sec: float = CROSSFADE_SEC) -> void:
	if DisplayServer.get_name() == "headless": return
	if _music_decks.size() < 2: return
	var next_path := _pick_next_game_track()
	if next_path.is_empty(): return
	var stream := _load_audio_stream(next_path, music_mode == "repeat_one")
	if stream == null: return
	var old_deck := _active_deck
	var new_deck := 1 - _active_deck
	_active_deck = new_deck
	_crossfade_triggered = false
	var rate := 1.0 / maxf(0.25, fade_sec)
	if is_instance_valid(_music_decks[old_deck]) and _music_decks[old_deck].playing:
		_deck_targets[old_deck] = 0.0
		_deck_fade_rates[old_deck] = rate
	var nd := _music_decks[new_deck]
	nd.stream = stream
	_deck_gains[new_deck] = 0.0
	_deck_targets[new_deck] = 1.0
	_deck_fade_rates[new_deck] = rate
	nd.volume_db = _get_deck_db(0.0)
	nd.play()

func start_game_playlist() -> void:
	if DisplayServer.get_name() == "headless": return
	_menu_music_active = false
	if _game_playlist_active: return
	_game_playlist_active = true
	_crossfade_to_next_game_track(2.0)

func set_master_volume(val: float) -> void:
	master_volume = clampf(val, 0.0, 1.0)
	_apply_volumes()
	_save_audio_settings()

func set_sfx_volume(val: float) -> void:
	sfx_volume = clampf(val, 0.0, 1.0)
	_apply_volumes()
	_save_audio_settings()

func set_muted(muted: bool) -> void:
	_muted = muted
	_apply_volumes()
	_save_audio_settings()

func play_sfx(sfx_name: String) -> void:
	if _muted or _players.is_empty() or (master_volume * sfx_volume) <= 0.001: return
	var stream: AudioStream = _streams.get(sfx_name, null)
	if stream == null: return
	var p := _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	p.stream = stream
	if sfx_name in ["tap", "draw", "hit", "land", "shuffle", "reorder", "creature_attack_creature", "creature_attack_player"]:
		p.pitch_scale = randf_range(0.91, 1.09)
	else:
		p.pitch_scale = randf_range(0.96, 1.04)
	p.play()

func _new_buf(duration: float) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(maxi(1, int(SAMPLE_RATE * duration)))
	buf.fill(0.0)
	return buf

func _filter_buf(buf: PackedFloat32Array, mode: String, cutoff_hz: float, q: float = 0.707) -> PackedFloat32Array:
	var n := buf.size()
	var out := PackedFloat32Array()
	out.resize(n)
	var omega: float = TAU * clampf(cutoff_hz, 20.0, float(SAMPLE_RATE) * 0.45) / float(SAMPLE_RATE)
	var sin_w: float = sin(omega)
	var cos_w: float = cos(omega)
	var alpha: float = sin_w / (2.0 * maxf(0.1, q))
	var b0 := 0.0; var b1 := 0.0; var b2 := 0.0
	var a0 := 1.0 + alpha; var a1 := -2.0 * cos_w; var a2 := 1.0 - alpha
	if mode == "lp":
		b0 = (1.0 - cos_w) * 0.5; b1 = 1.0 - cos_w; b2 = (1.0 - cos_w) * 0.5
	elif mode == "hp":
		b0 = (1.0 + cos_w) * 0.5; b1 = -(1.0 + cos_w); b2 = (1.0 + cos_w) * 0.5
	else: # bp
		b0 = alpha; b1 = 0.0; b2 = -alpha
	var x1 := 0.0; var x2 := 0.0; var y1 := 0.0; var y2 := 0.0
	for i in range(n):
		var x0 := buf[i]
		var y0 := (b0 * x0 + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0
		x2 = x1; x1 = x0; y2 = y1; y1 = y0
		out[i] = y0
	return out

func _buf_to_wav(buf: PackedFloat32Array, gain: float = 1.0) -> AudioStreamWAV:
	var count := buf.size()
	var data := PackedByteArray()
	data.resize(count * 2)
	var fade_n: int = mini(count / 4, int(SAMPLE_RATE * 0.003))
	for i in range(count):
		var s := buf[i] * gain
		if i < fade_n:
			s *= float(i) / float(maxi(1, fade_n))
		elif i > count - fade_n:
			s *= float(count - i) / float(maxi(1, fade_n))
		s = clampf(tanh(s), -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav

func _bake_all_streams() -> void:
	# 1. DRAW: crisp paper-on-felt slide followed by a light cardstock flick
	var draw_raw := _new_buf(0.12)
	for i in range(draw_raw.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var slide_env := exp(-pow((t - 0.032) / 0.022, 2.0))
		var flick_env := exp(-maxf(0.0, t - 0.068) * 95.0) if t >= 0.068 else 0.0
		draw_raw[i] = randf_range(-1.0, 1.0) * (slide_env * 0.55 + flick_env * 0.95)
	var draw_bp := _filter_buf(draw_raw, "bp", 2600.0, 1.1)
	for i in range(draw_bp.size()):
		var t := float(i) / float(SAMPLE_RATE)
		if t >= 0.068:
			var ft := t - 0.068
			draw_bp[i] += sin(TAU * lerpf(420.0, 180.0, minf(1.0, ft / 0.025)) * ft) * exp(-ft * 120.0) * 0.32
	_streams["draw"] = _buf_to_wav(draw_bp, 0.95)

	# 2. TAP: snappy sleeved-card flick + short table knock
	var tap_noise := _new_buf(0.065)
	for i in range(tap_noise.size()):
		var t := float(i) / float(SAMPLE_RATE)
		tap_noise[i] = randf_range(-1.0, 1.0) * exp(-t * 95.0)
	var tap_bp := _filter_buf(tap_noise, "bp", 2300.0, 1.4)
	for i in range(tap_bp.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var knock := sin(TAU * lerpf(210.0, 88.0, minf(1.0, t / 0.03)) * t) * exp(-t * 85.0)
		tap_bp[i] = tap_bp[i] * 0.85 + knock * 0.55
	_streams["tap"] = _buf_to_wav(tap_bp, 0.90)

	# 3. SHUFFLE: discrete riffle of 16 micro-card flips
	var shuf_raw := _new_buf(0.32)
	for k in range(16):
		var t0: float = 0.012 + float(k) * 0.017 + randf_range(-0.003, 0.003)
		var start_i := int(t0 * float(SAMPLE_RATE))
		var len_i := int(0.014 * float(SAMPLE_RATE))
		var amp: float = sin(PI * (float(k) / 15.0)) * 0.65 + 0.35
		for j in range(len_i):
			var idx := start_i + j
			if idx >= 0 and idx < shuf_raw.size():
				var jt := float(j) / float(SAMPLE_RATE)
				shuf_raw[idx] += randf_range(-1.0, 1.0) * exp(-jt * 220.0) * amp
	_streams["shuffle"] = _buf_to_wav(_filter_buf(shuf_raw, "bp", 2800.0, 0.9), 0.95)

	# 4. LAND: weighty card placement onto felt table
	var land_raw := _new_buf(0.11)
	for i in range(land_raw.size()):
		var t := float(i) / float(SAMPLE_RATE)
		land_raw[i] = randf_range(-1.0, 1.0) * exp(-t * 65.0)
	var land_lp := _filter_buf(land_raw, "lp", 950.0, 0.8)
	for i in range(land_lp.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var thud := sin(TAU * lerpf(135.0, 56.0, minf(1.0, t / 0.07)) * t) * exp(-t * 42.0)
		land_lp[i] = land_lp[i] * 0.65 + thud * 0.72
	_streams["land"] = _buf_to_wav(land_lp, 0.92)

	# 5. ATTACK: steel blade draw + forward lunge whoosh
	var atk_raw := _new_buf(0.17)
	for i in range(atk_raw.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 22.0) * minf(1.0, t / 0.008)
		var scrape := (sin(TAU * 1380.0 * t) * 0.16 + sin(TAU * 2190.0 * t) * 0.10) * exp(-t * 28.0)
		atk_raw[i] = randf_range(-1.0, 1.0) * env * 0.9 + scrape
	var atk_hp := _filter_buf(atk_raw, "bp", 2400.0, 0.85)
	_streams["attack"] = _buf_to_wav(atk_hp, 0.95)

	# 6. DECLARE_ATTACKERS: war-horn fifth + armor rattle
	var da_buf := _new_buf(0.24)
	for i in range(da_buf.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 10.0) * minf(1.0, t / 0.018)
		var f0 := lerpf(138.0, 146.83, minf(1.0, t / 0.05))
		var horn := sin(TAU * f0 * t) * 0.50 + sin(TAU * f0 * 2.0 * t) * 0.25 + sin(TAU * f0 * 1.5 * t) * 0.35 + sin(TAU * f0 * 3.0 * t) * 0.12
		var rattle := randf_range(-1.0, 1.0) * exp(-t * 55.0) * 0.25
		da_buf[i] = (horn + rattle) * env
	_streams["declare_attackers"] = _buf_to_wav(_filter_buf(da_buf, "lp", 1600.0, 0.8), 0.78)

	# 7. BLOCK: heavy shield wood-and-iron deflect
	var blk_noise := _new_buf(0.13)
	for i in range(blk_noise.size()):
		var t := float(i) / float(SAMPLE_RATE)
		blk_noise[i] = randf_range(-1.0, 1.0) * exp(-t * 75.0)
	var blk_bp := _filter_buf(blk_noise, "bp", 1500.0, 1.2)
	for i in range(blk_bp.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var wood := sin(TAU * lerpf(220.0, 95.0, minf(1.0, t / 0.05)) * t) * exp(-t * 40.0) * 0.65
		var iron := (sin(TAU * 740.0 * t) * 0.22 + sin(TAU * 1190.0 * t) * 0.15) * exp(-t * 36.0)
		blk_bp[i] = blk_bp[i] * 0.6 + wood + iron
	_streams["block"] = _buf_to_wav(blk_bp, 0.90)

	# 8. HIT & COMBAT_DAMAGE: punchy body thud + leather/armor crunch
	var hit_noise := _new_buf(0.15)
	for i in range(hit_noise.size()):
		var t := float(i) / float(SAMPLE_RATE)
		hit_noise[i] = randf_range(-1.0, 1.0) * exp(-t * 55.0)
	var hit_bp := _filter_buf(hit_noise, "bp", 1150.0, 0.95)
	for i in range(hit_bp.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var punch := sin(TAU * lerpf(145.0, 44.0, minf(1.0, t / 0.09)) * t) * exp(-t * 24.0) * 0.95
		hit_bp[i] = hit_bp[i] * 0.75 + punch
	_streams["hit"] = _buf_to_wav(hit_bp, 1.05)

	var cd_buf := _new_buf(0.16)
	for i in range(cd_buf.size()):
		var t := float(i) / float(SAMPLE_RATE)
		cd_buf[i] = randf_range(-1.0, 1.0) * exp(-t * 48.0)
	var cd_lp := _filter_buf(cd_buf, "lp", 900.0, 0.9)
	for i in range(cd_lp.size()):
		var t := float(i) / float(SAMPLE_RATE)
		cd_lp[i] = cd_lp[i] * 0.65 + sin(TAU * lerpf(120.0, 40.0, minf(1.0, t / 0.10)) * t) * exp(-t * 22.0) * 0.90
	_streams["combat_damage"] = _buf_to_wav(cd_lp, 0.95)

	# 9. DIE: hollow tomb thud + ash crumble
	var die_raw := _new_buf(0.24)
	for i in range(die_raw.size()):
		var t := float(i) / float(SAMPLE_RATE)
		die_raw[i] = randf_range(-1.0, 1.0) * exp(-t * 16.0) * minf(1.0, t / 0.012)
	var die_lp := _filter_buf(die_raw, "lp", 720.0, 0.85)
	for i in range(die_lp.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var thud := sin(TAU * lerpf(115.0, 46.0, minf(1.0, t / 0.16)) * t) * exp(-t * 14.0) * 0.65
		die_lp[i] = die_lp[i] * 0.60 + thud
	_streams["die"] = _buf_to_wav(die_lp, 0.85)

	# 10. EXILE: airy rift banish whoosh + soft glass shimmer
	var ex_raw := _new_buf(0.24)
	for i in range(ex_raw.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var env := sin(PI * (t / 0.24)) * exp(-t * 6.0)
		ex_raw[i] = randf_range(-1.0, 1.0) * env
	var ex_bp := _filter_buf(ex_raw, "bp", 1900.0, 1.2)
	for i in range(ex_bp.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var shim := (sin(TAU * 1174.66 * t) + sin(TAU * 1760.0 * t) * 0.6) * exp(-t * 14.0) * 0.18
		ex_bp[i] = ex_bp[i] * 0.70 + shim
	_streams["exile"] = _buf_to_wav(ex_bp, 0.78)

	# 11. CAST: smooth arcane air-whoosh + warm low resonance
	var cast_raw := _new_buf(0.18)
	for i in range(cast_raw.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 16.0) * minf(1.0, t / 0.022)
		cast_raw[i] = randf_range(-1.0, 1.0) * env
	var cast_bp := _filter_buf(cast_raw, "bp", 1350.0, 0.95)
	for i in range(cast_bp.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 16.0) * minf(1.0, t / 0.022)
		var body := (sin(TAU * 220.0 * t) * 0.35 + sin(TAU * 329.63 * t) * 0.22) * env
		cast_bp[i] = cast_bp[i] * 0.65 + body
	_streams["cast"] = _buf_to_wav(cast_bp, 0.80)

	# 12. RESOLVE: warm plucked acoustic triad
	var res_buf := _new_buf(0.26)
	for i in range(res_buf.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var p1 := sin(TAU * 523.25 * t) * exp(-t * 14.0) * 0.40
		var p2 := sin(TAU * 659.25 * maxf(0.0, t - 0.035)) * exp(-maxf(0.0, t - 0.035) * 14.0) * (0.35 if t >= 0.035 else 0.0)
		var p3 := sin(TAU * 783.99 * maxf(0.0, t - 0.070)) * exp(-maxf(0.0, t - 0.070) * 12.0) * (0.30 if t >= 0.070 else 0.0)
		res_buf[i] = p1 + p2 + p3
	_streams["resolve"] = _buf_to_wav(_filter_buf(res_buf, "lp", 2200.0, 0.7), 0.72)

	# 13. FIZZLE: airy power-down hiss + dull muted thump
	var fiz_raw := _new_buf(0.20)
	for i in range(fiz_raw.size()):
		var t := float(i) / float(SAMPLE_RATE)
		fiz_raw[i] = randf_range(-1.0, 1.0) * exp(-t * 18.0) * minf(1.0, t / 0.006)
	var fiz_bp := _filter_buf(fiz_raw, "lp", 1100.0, 1.0)
	for i in range(fiz_bp.size()):
		var t := float(i) / float(SAMPLE_RATE)
		fiz_bp[i] = fiz_bp[i] * 0.75 + sin(TAU * lerpf(150.0, 68.0, minf(1.0, t / 0.15)) * t) * exp(-t * 22.0) * 0.45
	_streams["fizzle"] = _buf_to_wav(fiz_bp, 0.80)

	# 14. LIFE GAIN & LIFE LOSS
	var lg_buf := _new_buf(0.20)
	for i in range(lg_buf.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var n1 := sin(TAU * 587.33 * t) * exp(-t * 16.0) * 0.35
		var n2 := sin(TAU * 880.0 * maxf(0.0, t - 0.055)) * exp(-maxf(0.0, t - 0.055) * 14.0) * (0.35 if t >= 0.055 else 0.0)
		lg_buf[i] = n1 + n2
	_streams["life_gain"] = _buf_to_wav(_filter_buf(lg_buf, "lp", 2000.0, 0.7), 0.65)

	var ll_buf := _new_buf(0.20)
	for i in range(ll_buf.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var lub := sin(TAU * lerpf(92.0, 52.0, minf(1.0, t / 0.05)) * t) * exp(-t * 42.0) * 0.75
		var dt2 := maxf(0.0, t - 0.075)
		var dub := sin(TAU * lerpf(78.0, 44.0, minf(1.0, dt2 / 0.06)) * dt2) * exp(-dt2 * 36.0) * (0.55 if t >= 0.075 else 0.0)
		ll_buf[i] = lub + dub
	_streams["life_loss"] = _buf_to_wav(ll_buf, 0.85)

	# 15. COUNTER UP & COUNTER DOWN: acrylic bead / die clack
	var cu_buf := _new_buf(0.045)
	for i in range(cu_buf.size()):
		var t := float(i) / float(SAMPLE_RATE)
		cu_buf[i] = (sin(TAU * 1420.0 * t) * 0.45 + sin(TAU * 2380.0 * t) * 0.30 + randf_range(-0.35, 0.35)) * exp(-t * 110.0)
	_streams["counter_up"] = _buf_to_wav(cu_buf, 0.60)

	var cd2_buf := _new_buf(0.045)
	for i in range(cd2_buf.size()):
		var t := float(i) / float(SAMPLE_RATE)
		cd2_buf[i] = (sin(TAU * 980.0 * t) * 0.45 + sin(TAU * 1640.0 * t) * 0.30 + randf_range(-0.35, 0.35)) * exp(-t * 110.0)
	_streams["counter_down"] = _buf_to_wav(cd2_buf, 0.60)

	# 16. TOKEN: crisp card snap + light wooden token clack
	var tok_raw := _new_buf(0.10)
	for i in range(tok_raw.size()):
		var t := float(i) / float(SAMPLE_RATE)
		tok_raw[i] = randf_range(-1.0, 1.0) * exp(-t * 80.0)
	var tok_bp := _filter_buf(tok_raw, "bp", 1900.0, 1.2)
	for i in range(tok_bp.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var clack := (sin(TAU * 540.0 * t) * 0.35 + sin(TAU * 810.0 * t) * 0.22) * exp(-t * 55.0)
		tok_bp[i] = tok_bp[i] * 0.65 + clack
	_streams["token"] = _buf_to_wav(tok_bp, 0.78)

	# 17. TURN: soft warm acoustic chime
	var trn_buf := _new_buf(0.28)
	for i in range(trn_buf.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 10.0) * minf(1.0, t / 0.012)
		trn_buf[i] = (sin(TAU * 293.66 * t) * 0.42 + sin(TAU * 440.0 * t) * 0.28) * env
	_streams["turn"] = _buf_to_wav(_filter_buf(trn_buf, "lp", 1500.0, 0.7), 0.62)

	# 18. COMMANDER_ETB: warm brass/bell chord + felt placement thud
	var cmd_buf := _new_buf(0.30)
	for i in range(cmd_buf.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 8.5) * minf(1.0, t / 0.014)
		var thud := sin(TAU * lerpf(140.0, 58.0, minf(1.0, t / 0.06)) * t) * exp(-t * 40.0) * 0.55
		var chord := (sin(TAU * 220.0 * t) * 0.38 + sin(TAU * 329.63 * t) * 0.30 + sin(TAU * 440.0 * t) * 0.24) * env
		cmd_buf[i] = thud + chord
	_streams["commander_etb"] = _buf_to_wav(_filter_buf(cmd_buf, "lp", 1800.0, 0.7), 0.78)

	# 19. LOYALTY: soft planeswalker spark shimmer
	var loy_buf := _new_buf(0.18)
	for i in range(loy_buf.size()):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 14.0) * minf(1.0, t / 0.01)
		loy_buf[i] = (sin(TAU * 659.25 * t) * 0.32 + sin(TAU * 987.77 * t) * 0.22 + randf_range(-0.12, 0.12) * exp(-t * 25.0)) * env
	_streams["loyalty"] = _buf_to_wav(_filter_buf(loy_buf, "lp", 2400.0, 0.7), 0.65)

	# 20. PHASE_TICK: subtle mechanical watch tick
	var pt_buf := _new_buf(0.028)
	for i in range(pt_buf.size()):
		var t := float(i) / float(SAMPLE_RATE)
		pt_buf[i] = randf_range(-1.0, 1.0) * exp(-t * 190.0)
	_streams["phase_tick"] = _buf_to_wav(_filter_buf(pt_buf, "bp", 3100.0, 1.6), 0.45)

	# 21. DICE: 4 rapid polyhedral plastic-on-wood clatter taps
	var dice_buf := _new_buf(0.18)
	for k in range(4):
		var t0: float = float(k) * 0.036 + randf_range(0.0, 0.008)
		var s_i := int(t0 * float(SAMPLE_RATE))
		var amp: float = 1.0 - float(k) * 0.20
		for j in range(int(0.025 * float(SAMPLE_RATE))):
			var idx := s_i + j
			if idx >= 0 and idx < dice_buf.size():
				var jt := float(j) / float(SAMPLE_RATE)
				dice_buf[idx] += (sin(TAU * 1120.0 * jt) * 0.35 + sin(TAU * 1860.0 * jt) * 0.25 + randf_range(-0.45, 0.45)) * exp(-jt * 140.0) * amp
	_streams["dice"] = _buf_to_wav(dice_buf, 0.68)
	var mp3_overrides := {
		"draw": "res://draw_card.mp3",
		"shuffle": "res://shuffle_deck.mp3",
		"reorder": "res://reorder_card.mp3",
		"creature_attack_creature": "res://creature_attack_creature.mp3",
		"creature_attack_player": "res://creature_attack_player.mp3"
	}
	for s_key in mp3_overrides.keys():
		var mp3_stream := _load_audio_stream(str(mp3_overrides[s_key]), false)
		if mp3_stream != null:
			_streams[s_key] = mp3_stream
	if not _streams.has("reorder") and _streams.has("draw"):
		_streams["reorder"] = _streams["draw"]
	if not _streams.has("creature_attack_creature") and _streams.has("combat_damage"):
		_streams["creature_attack_creature"] = _streams["combat_damage"]
	if not _streams.has("creature_attack_player") and _streams.has("hit"):
		_streams["creature_attack_player"] = _streams["hit"]
