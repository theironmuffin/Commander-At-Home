class_name DeckStorageAndImporter
extends RefCounted

var loader: DeckLoader = null
var engine: Node = null

func setup(p_loader: DeckLoader) -> void:
	loader = p_loader
	engine = p_loader.engine

static func validate_commander_deck(deck_dict: Dictionary) -> Dictionary:
	var warnings: Array[String] = []
	var cards: Array = deck_dict.get("cards", [])
	var cmd_str: String = str(deck_dict.get("commander", "")).strip_edges()
	var cmd_names: Array[String] = []
	for part in cmd_str.split(" | "):
		var p := part.strip_edges()
		if not p.is_empty(): cmd_names.append(p.to_lower())

	var total_count := 0
	var name_counts: Dictionary = {}
	var cmd_ci: Array[String] = []
	var has_ci_data := false
	var basic_lands := ["plains", "island", "swamp", "mountain", "forest", "wastes", "snow-covered plains", "snow-covered island", "snow-covered swamp", "snow-covered mountain", "snow-covered forest", "snow-covered wastes"]
	var relentless := ["relentless rats", "shadowborn apostle", "persistent petitioners", "dragon's approach", "rat colony", "slime against humanity", "hare apparent", "nazgul", "nazgûl", "seven dwarves"]

	for entry in cards:
		if not (entry is Dictionary): continue
		var q: int = maxi(1, int(entry.get("quantity", 1)))
		var nm: String = str(entry.get("name", "")).strip_edges()
		var nm_l := nm.to_lower()
		total_count += q
		name_counts[nm_l] = int(name_counts.get(nm_l, 0)) + q
		if nm_l in cmd_names and entry.has("color_identity") and entry["color_identity"] is Array:
			has_ci_data = true
			for c in entry["color_identity"]:
				var cs := str(c).to_upper()
				if not (cs in cmd_ci): cmd_ci.append(cs)

	# If commander is not listed inside cards array, add commander count
	for cn in cmd_names:
		if not name_counts.has(cn):
			total_count += 1

	if cmd_names.size() > 2:
		warnings.append("Too many commanders (%d; max 2 with Partner)" % cmd_names.size())
	elif cmd_names.size() == 2:
		var p_ok_cnt := 0
		for entry in cards:
			if not (entry is Dictionary): continue
			var enm_l := str(entry.get("name", "")).strip_edges().to_lower()
			if enm_l in cmd_names:
				var e_ol := str(entry.get("oracle_text", "")).to_lower()
				if "partner" in e_ol or "friends forever" in e_ol or "choose a background" in e_ol or "doctor's companion" in e_ol or "background" in str(entry.get("type_line", "")).to_lower():
					p_ok_cnt += 1
		if p_ok_cnt < 2 and cards.any(func(x): return x is Dictionary and x.has("oracle_text")):
			warnings.append("Two commanders require Partner / Friends Forever / Background / Doctor's Companion")
	if total_count != 100:
		warnings.append("Card count is %d (Commander requires 100)" % total_count)

	for nm_l in name_counts.keys():
		var cnt: int = int(name_counts[nm_l])
		if cnt > 1 and not (nm_l in basic_lands) and not (nm_l in relentless):
			warnings.append("Singleton violation: %dx %s" % [cnt, nm_l.capitalize()])

	if has_ci_data:
		for entry in cards:
			if not (entry is Dictionary): continue
			var ci = entry.get("color_identity", null)
			if ci is Array:
				for c in ci:
					var cs := str(c).to_upper()
					if not cs.is_empty() and not (cs in cmd_ci):
						warnings.append("Color Identity (CR 903.4): %s has {%s}" % [str(entry.get("name", "Card")), cs])
						break

	var comp_nm := str(deck_dict.get("companion", "")).strip_edges().to_lower() if deck_dict.has("companion") else ""
	if not comp_nm.is_empty():
		var comp_entry: Dictionary = {}
		for e in cards:
			if e is Dictionary and str(e.get("name", "")).strip_edges().to_lower() == comp_nm:
				comp_entry = e; break
		if not comp_entry.is_empty():
			if has_ci_data and comp_entry.get("color_identity") is Array:
				for c_ci in (comp_entry["color_identity"] as Array):
					var cs_c := str(c_ci).to_upper()
					if not cs_c.is_empty() and not (cs_c in cmd_ci):
						warnings.append("Companion Color Identity: %s has {%s}" % [str(comp_entry.get("name", "Companion")), cs_c])
						break
			var comp_chk := MagicRules.validate_companion_restriction(comp_entry, cards)
			if not bool(comp_chk.get("valid", true)):
				warnings.append(str(comp_chk.get("reason", "Companion restriction failed")))

	var summary := "✓ Legal 100-card Commander deck" if warnings.is_empty() else ("⚠ " + " | ".join(warnings.slice(0, 3)))
	return {"valid": warnings.is_empty(), "warnings": warnings, "total_count": total_count, "summary": summary}


func _load_deck_cache() -> Dictionary:
	var merged := {}
	var cm_cache = CardManager.load_cache_from_disk()
	if cm_cache is Dictionary:
		merged = cm_cache.duplicate(true)
	if FileAccess.file_exists(loader.MOBILE_DECK_CACHE_PATH):
		var f := FileAccess.open(loader.MOBILE_DECK_CACHE_PATH, FileAccess.READ)
		if f:
			var json := JSON.new()
			if json.parse(f.get_as_text()) == OK and json.get_data() is Dictionary:
				var u_cache: Dictionary = json.get_data()
				for k in u_cache.keys():
					if not merged.has(k):
						merged[k] = u_cache[k]
	return merged


func _save_deck_cache(cache: Dictionary) -> void:
	CardManager.save_cache_to_disk(cache)
	var f := FileAccess.open(loader.MOBILE_DECK_CACHE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(cache))


func import_deck_from_url_multi(url: String, line_edit: LineEdit, import_btn: Button, refresh_callback: Callable) -> void:
	var clean_url := url.strip_edges()
	import_btn.disabled = true
	import_btn.text = "FETCHING..."

	var http := HTTPRequest.new()
	http.use_threads = true
	http.timeout = 15.0
	engine.add_child(http)
	var http_id := http.get_instance_id()
	var headers := [
		"User-Agent: MTGBrawlSim/1.0",
		"Accept: application/json"
	]

	if "archidekt.com/decks/" in clean_url:
		var parts := clean_url.split("archidekt.com/decks/")
		if parts.size() > 1:
			var deck_id := parts[1].split("#")[0].split("?")[0].split("/")[0].strip_edges()
			var api_url := "https://archidekt.com/api/decks/%s/" % deck_id
			http.request_completed.connect(func(res, code, _hdr, body):
				_on_archidekt_loaded_multi(res, code, body, deck_id, line_edit, import_btn, refresh_callback, http_id)
			)
			var err := http.request(api_url, headers)
			if err != OK:
				import_btn.text = "ERR %d" % err
				import_btn.disabled = false
				http.queue_free()
			return

	elif "moxfield.com/decks/" in clean_url:
		var parts := clean_url.split("moxfield.com/decks/")
		if parts.size() > 1:
			var deck_id := parts[1].split("#")[0].split("?")[0].split("/")[0].strip_edges()
			var mox_headers := headers.duplicate()
			var api_url := "https://api2.moxfield.com/v2/decks/all/%s" % deck_id
			http.request_completed.connect(func(res, code, _hdr, body):
				if code == 403:
					# Retry v3 endpoint once in case v2 is rate-limited/blocked
					var req2 := HTTPRequest.new()
					req2.use_threads = true
					req2.timeout = 15.0
					engine.add_child(req2)
					var req2_id := req2.get_instance_id()
					var old_req := instance_from_id(http_id)
					if old_req and is_instance_valid(old_req): old_req.queue_free()
					req2.request_completed.connect(func(r2, c2, _h2, b2):
						_on_moxfield_loaded_multi(r2, c2, b2, deck_id, line_edit, import_btn, refresh_callback, req2_id)
					)
					req2.request("https://api2.moxfield.com/v3/decks/all/%s" % deck_id, mox_headers)
					return
				_on_moxfield_loaded_multi(res, code, body, deck_id, line_edit, import_btn, refresh_callback, http_id)
			)
			var err := http.request(api_url, mox_headers)
			if err != OK:
				import_btn.text = "ERR %d" % err
				import_btn.disabled = false
				http.queue_free()
			return

	elif "\n" in clean_url or clean_url.begins_with("1 ") or clean_url.begins_with("1x "):
		http.queue_free()
		_import_plain_text_decklist(clean_url, line_edit, import_btn, refresh_callback)
		return

	line_edit.text = "Invalid URL or Decklist."
	import_btn.disabled = false
	import_btn.text = "IMPORT"
	http.queue_free()



func _save_deck_entry_with_status(cache_key: String, deck_name: String, commander: String, cards_array: Array, updated_at: String, attractions_array: Array = []) -> Dictionary:
	if cards_array.is_empty():
		return {"status": "error", "name": ""}
	var deck_hash: String = str((deck_name + "|" + commander + "|" + JSON.stringify(cards_array) + "|" + JSON.stringify(attractions_array)).hash())
	var cache := _load_deck_cache()
	var status := "new"
	if cache.has(cache_key) and cache[cache_key] is Dictionary:
		var prev: Dictionary = cache[cache_key]
		var prev_hash := str(prev.get("deck_hash", ""))
		if prev_hash.is_empty():
			prev_hash = str((str(prev.get("deckName", "")) + "|" + str(prev.get("commander", "")) + "|" + JSON.stringify(prev.get("cards", []))).hash())
		status = "unchanged" if prev_hash == deck_hash else "updated"
	cache[cache_key] = {
		"deckName": deck_name,
		"commander": commander,
		"cards": cards_array,
		"attractions": attractions_array,
		"updated_at": updated_at,
		"deck_hash": deck_hash
	}
	_save_deck_cache(cache)
	return {"status": status, "name": deck_name}



func _is_allowed_archidekt_format(data: Dictionary) -> bool:
	var raw_df: Variant = data.get("deckFormat", data.get("format", null))
	if raw_df == null:
		return true
	if raw_df is int or raw_df is float:
		return int(raw_df) in loader.ALLOWED_ARCHIDEKT_FORMATS
	if raw_df is Dictionary:
		var df_id := int((raw_df as Dictionary).get("id", -1))
		if df_id in loader.ALLOWED_ARCHIDEKT_FORMATS:
			return true
		var df_name := str((raw_df as Dictionary).get("name", "")).to_lower()
		return "commander" in df_name or "edh" in df_name or "cedh" in df_name
	var s := str(raw_df).strip_edges().to_lower()
	if s.is_valid_int():
		return s.to_int() in loader.ALLOWED_ARCHIDEKT_FORMATS
	return "commander" in s or "edh" in s or "cedh" in s


func _is_allowed_moxfield_format(data: Dictionary) -> bool:
	var fmt := str(data.get("format", "")).strip_edges().to_lower()
	if fmt.is_empty():
		return true
	return fmt in loader.ALLOWED_MOXFIELD_FORMATS


func _cache_archidekt_deck_dict(deck_id: String, data: Dictionary) -> Dictionary:
	if not _is_allowed_archidekt_format(data):
		return {"status": "unsupported_format", "name": str(data.get("name", "Deck"))}
	var deck_name: String = str(data.get("name", "Archidekt Deck"))
	var updated_at: String = str(data.get("updatedAt", "")).strip_edges()
	var cards_array := []
	var attractions_array := []
	var commander := ""
	for item in data.get("cards", []):
		var qty: int = item.get("quantity", 1)
		var c_data: Dictionary = item.get("card", {})
		var oracle: Dictionary = c_data.get("oracleCard", {})
		var c_name: String = oracle.get("name", c_data.get("name", ""))
		if c_name.is_empty(): continue
		var cats: Array = item.get("categories", [])
		if "Commander" in cats:
			commander = c_name if commander.is_empty() else (commander + " | " + c_name)
		var entry := {"name": c_name, "quantity": qty}
		var s_id: String = str(c_data.get("uid", "")).strip_edges()
		var s_set: String = str(c_data.get("edition", {}).get("editioncode", "")).strip_edges().to_lower()
		var s_cn: String = str(c_data.get("collectorNumber", "")).strip_edges()
		if not s_id.is_empty(): entry["scryfall_id"] = s_id
		if not s_set.is_empty(): entry["set"] = s_set
		if not s_cn.is_empty(): entry["collector_number"] = s_cn
		var mod_str: String = str(item.get("modifier", "")).strip_edges().to_lower()
		if "foil" in mod_str or "etched" in mod_str: entry["is_foil"] = true
		var is_attr: bool = ("Attraction" in cats) or ("Attractions" in cats) or ("attraction" in str(oracle.get("type", "")).to_lower())
		if is_attr:
			attractions_array.append(entry)
		else:
			cards_array.append(entry)
	return _save_deck_entry_with_status("archidekt_" + deck_id, deck_name, commander, cards_array, updated_at, attractions_array)


func _cache_moxfield_deck_dict(deck_id: String, data: Dictionary) -> Dictionary:
	if not _is_allowed_moxfield_format(data):
		return {"status": "unsupported_format", "name": str(data.get("name", "Deck"))}
	var deck_name: String = str(data.get("name", "Moxfield Deck"))
	var updated_at: String = str(data.get("lastUpdatedAtUtc", "")).strip_edges()
	var cards_array := []
	var attractions_array := []
	var commander := ""
	for c_name in data.get("commanders", {}).keys():
		commander = c_name if commander.is_empty() else (commander + " | " + c_name)
		var m_entry: Dictionary = data["commanders"][c_name]
		var m_card: Dictionary = m_entry.get("card", {})
		var entry := {"name": c_name, "quantity": m_entry.get("quantity", 1)}
		var s_id: String = str(m_card.get("scryfall_id", "")).strip_edges()
		var s_set: String = str(m_card.get("set", "")).strip_edges().to_lower()
		var s_cn: String = str(m_card.get("cn", "")).strip_edges()
		if not s_id.is_empty(): entry["scryfall_id"] = s_id
		if not s_set.is_empty(): entry["set"] = s_set
		if not s_cn.is_empty(): entry["collector_number"] = s_cn
		var f_str: String = str(m_entry.get("finish", "")).strip_edges().to_lower()
		if f_str == "foil" or f_str == "etched": entry["is_foil"] = true
		cards_array.append(entry)
	for c_name in data.get("mainboard", {}).keys():
		var m_entry: Dictionary = data["mainboard"][c_name]
		var m_card: Dictionary = m_entry.get("card", {})
		var entry := {"name": c_name, "quantity": m_entry.get("quantity", 1)}
		var s_id: String = str(m_card.get("scryfall_id", "")).strip_edges()
		var s_set: String = str(m_card.get("set", "")).strip_edges().to_lower()
		var s_cn: String = str(m_card.get("cn", "")).strip_edges()
		if not s_id.is_empty(): entry["scryfall_id"] = s_id
		if not s_set.is_empty(): entry["set"] = s_set
		if not s_cn.is_empty(): entry["collector_number"] = s_cn
		var f_str: String = str(m_entry.get("finish", "")).strip_edges().to_lower()
		if f_str == "foil" or f_str == "etched": entry["is_foil"] = true
		cards_array.append(entry)
	var mox_attr: Variant = data.get("attractions", {})
	if mox_attr is Dictionary:
		for a_name in (mox_attr as Dictionary).keys():
			var m_entry: Dictionary = mox_attr[a_name]
			var m_card: Dictionary = m_entry.get("card", {})
			var entry := {"name": a_name, "quantity": m_entry.get("quantity", 1)}
			var s_id: String = str(m_card.get("scryfall_id", "")).strip_edges()
			var s_set: String = str(m_card.get("set", "")).strip_edges().to_lower()
			var s_cn: String = str(m_card.get("cn", "")).strip_edges()
			if not s_id.is_empty(): entry["scryfall_id"] = s_id
			if not s_set.is_empty(): entry["set"] = s_set
			if not s_cn.is_empty(): entry["collector_number"] = s_cn
			var f_str: String = str(m_entry.get("finish", "")).strip_edges().to_lower()
			if f_str == "foil" or f_str == "etched": entry["is_foil"] = true
			attractions_array.append(entry)
	return _save_deck_entry_with_status("moxfield_" + deck_id, deck_name, commander, cards_array, updated_at, attractions_array)


func _http_get_json(url: String, headers: Array, status_lbl: Label = null) -> Dictionary:
	var backoff := [2.5, 5.0, 8.0]
	for attempt in range(4):
		if loader._bulk_cancel_requested:
			return {"ok": false, "code": 0, "err": ERR_SKIP, "data": null}
		var http := HTTPRequest.new()
		http.use_threads = true
		http.timeout = 20.0
		engine.add_child(http)
		var err := http.request(url, headers)
		if err != OK:
			http.queue_free()
			return {"ok": false, "code": 0, "err": err, "data": null}
		var res_arr: Array = await http.request_completed
		if is_instance_valid(http):
			http.queue_free()
		var res: int = int(res_arr[0])
		var code: int = int(res_arr[1])
		var resp_headers: PackedStringArray = res_arr[2]
		var body: PackedByteArray = res_arr[3]
		if code == 429 and attempt < backoff.size():
			var wait_s: float = float(backoff[attempt])
			for h in resp_headers:
				var hl := h.to_lower()
				if hl.begins_with("retry-after:"):
					var ra := h.split(":", false, 1)
					if ra.size() > 1 and ra[1].strip_edges().is_valid_float():
						wait_s = clampf(ra[1].strip_edges().to_float(), 1.5, 15.0)
			if status_lbl != null and is_instance_valid(status_lbl):
				status_lbl.text = "Rate-limited (HTTP 429) — retrying in %.1fs..." % wait_s
			await engine.get_tree().create_timer(wait_s).timeout
			continue
		if res != HTTPRequest.RESULT_SUCCESS or code != 200:
			return {"ok": false, "code": code, "err": res, "data": null}
		var json := JSON.new()
		if json.parse(body.get_string_from_utf8()) == OK:
			return {"ok": true, "code": code, "err": OK, "data": json.get_data()}
		return {"ok": false, "code": code, "err": ERR_PARSE_ERROR, "data": null}
	return {"ok": false, "code": 429, "err": HTTPRequest.RESULT_SUCCESS, "data": null}


func _http_get_text(url: String, headers: Array, status_lbl: Label = null) -> Dictionary:
	var backoff := [2.5, 5.0, 8.0]
	for attempt in range(4):
		if loader._bulk_cancel_requested:
			return {"ok": false, "code": 0, "text": ""}
		var http := HTTPRequest.new()
		http.use_threads = true
		http.timeout = 20.0
		engine.add_child(http)
		var err := http.request(url, headers)
		if err != OK:
			http.queue_free()
			return {"ok": false, "code": 0, "text": ""}
		var res_arr: Array = await http.request_completed
		if is_instance_valid(http):
			http.queue_free()
		var res: int = int(res_arr[0])
		var code: int = int(res_arr[1])
		var body: PackedByteArray = res_arr[3]
		if code == 429 and attempt < backoff.size():
			var wait_s: float = float(backoff[attempt])
			if status_lbl != null and is_instance_valid(status_lbl):
				status_lbl.text = "Rate-limited (HTTP 429) — retrying in %.1fs..." % wait_s
			await engine.get_tree().create_timer(wait_s).timeout
			continue
		if res != HTTPRequest.RESULT_SUCCESS or code != 200:
			return {"ok": false, "code": code, "text": ""}
		return {"ok": true, "code": code, "text": body.get_string_from_utf8()}
	return {"ok": false, "code": 429, "text": ""}


func import_user_commander_decks(site: String, username: String, bulk_btn: Button, status_vbox: Control, progress_bar: ProgressBar, status_lbl: Label, refresh_callback: Callable) -> void:
	loader._bulk_import_active = true
	loader._bulk_cancel_requested = false
	bulk_btn.text = "CANCEL"
	bulk_btn.disabled = false
	status_vbox.visible = true
	progress_bar.visible = true
	progress_bar.min_value = 0.0
	progress_bar.max_value = 100.0
	progress_bar.value = 0.0
	status_lbl.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0, 1.0))
	status_lbl.text = "Fetching Commander deck list for %s on %s..." % [username, site]

	var headers := ["User-Agent: MTGBrawlSim/1.0", "Accept: application/json"]
	var deck_queue: Array = []
	var skipped_format_count: int = 0
	var list_err_code: int = 0
	var is_arch := (site.to_lower() == "archidekt")
	var arch_base := "https://archidekt.com/api/decks/v3/"
	var page := 1
	var seen_ids := {}

	while not loader._bulk_cancel_requested and page <= 25:
		if not is_instance_valid(status_lbl):
			loader._bulk_import_active = false
			return
		var list_url := ""
		if is_arch:
			list_url = "%s?ownerUsername=%s&pageSize=100&page=%d" % [arch_base, username.uri_encode(), page]
		else:
			list_url = "https://api2.moxfield.com/v2/decks/search-sfw?authorUserNames=%s&pageNumber=%d&pageSize=50" % [username.uri_encode(), page]
		var resp: Dictionary = await _http_get_json(list_url, headers, status_lbl)
		if not is_arch and (not bool(resp.get("ok", false)) or not (resp.get("data") is Dictionary)) and int(resp.get("code", 0)) in [403, 404]:
			var alt_mox_url := "https://api2.moxfield.com/v2/users/%s/decks?pageNumber=%d&pageSize=50" % [username.uri_encode(), page]
			resp = await _http_get_json(alt_mox_url, headers, status_lbl)
		if not bool(resp.get("ok", false)) or not (resp.get("data") is Dictionary):
			list_err_code = int(resp.get("code", 0))
			break
		var d: Dictionary = resp["data"]
		if is_arch:
			var results: Array = d.get("results", [])
			for item in results:
				if item is Dictionary and item.has("id"):
					var did := str(int(item["id"]))
					if seen_ids.has(did): continue
					seen_ids[did] = true
					if _is_allowed_archidekt_format(item):
						deck_queue.append({"id": did, "name": str(item.get("name", "Archidekt Deck")), "updated_at": str(item.get("updatedAt", "")).strip_edges()})
					else:
						skipped_format_count += 1
			var tot_pages_a: int = int(d.get("totalPages", 1))
			if is_instance_valid(status_lbl):
				status_lbl.text = "Found %d Commander deck(s) (page %d/%d)..." % [deck_queue.size(), page, maxi(1, tot_pages_a)]
			if results.is_empty() or (d.has("totalPages") and page >= tot_pages_a) or (not d.has("totalPages") and d.get("next", null) == null):
				break
		else:
			var results: Array = d.get("data", [])
			for item in results:
				if item is Dictionary and item.has("publicId"):
					if _is_allowed_moxfield_format(item):
						deck_queue.append({"id": str(item["publicId"]), "name": str(item.get("name", "Moxfield Deck")), "updated_at": str(item.get("lastUpdatedAtUtc", "")).strip_edges()})
					else:
						skipped_format_count += 1
			var tot_pages: int = int(d.get("totalPages", 1))
			if is_instance_valid(status_lbl):
				status_lbl.text = "Found %d Commander deck(s) (page %d/%d)..." % [deck_queue.size(), page, maxi(1, tot_pages)]
			if page >= tot_pages or results.is_empty():
				break
		page += 1
		await engine.get_tree().create_timer(1.1).timeout

	if loader._bulk_cancel_requested:
		loader._bulk_import_active = false
		if is_instance_valid(bulk_btn):
			bulk_btn.text = "IMPORT ALL"
			bulk_btn.disabled = false
		if is_instance_valid(status_lbl):
			status_lbl.text = "Import cancelled."
			status_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.30, 1.0))
		return

	if deck_queue.is_empty():
		loader._bulk_import_active = false
		if is_instance_valid(bulk_btn):
			bulk_btn.text = "IMPORT ALL"
			bulk_btn.disabled = false
		if is_instance_valid(progress_bar):
			progress_bar.visible = false
		if is_instance_valid(status_lbl):
			if list_err_code == 403:
				status_lbl.text = "%s returned HTTP 403 (blocked/rate-limited). Try single deck URLs." % site
			elif list_err_code != 0:
				status_lbl.text = "Could not fetch %s decks (HTTP %d)." % [site, list_err_code]
			else:
				status_lbl.text = "No public Commander decks found for '%s' on %s." % [username, site]
			status_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.30, 1.0))
		return

	if is_instance_valid(progress_bar):
		progress_bar.max_value = float(deck_queue.size())
		progress_bar.value = 0.0

	var new_count := 0
	var updated_count := 0
	var unchanged_count := 0
	var failed_count := 0
	var existing_cache := _load_deck_cache()
	for i in range(deck_queue.size()):
		if loader._bulk_cancel_requested or not is_instance_valid(status_lbl):
			break
		var entry: Dictionary = deck_queue[i]
		var d_id: String = str(entry["id"])
		var d_name: String = str(entry["name"])
		var d_upd: String = str(entry.get("updated_at", ""))
		var cache_key: String = ("archidekt_" if is_arch else "moxfield_") + d_id
		var existing_entry: Variant = existing_cache.get(cache_key, null)
		if existing_entry is Dictionary and not d_upd.is_empty() and str(existing_entry.get("updated_at", "")) == d_upd:
			unchanged_count += 1
			status_lbl.text = "Up to date (%d/%d): %s" % [i + 1, deck_queue.size(), d_name]
			if is_instance_valid(progress_bar):
				progress_bar.value = float(i + 1)
			continue

		status_lbl.text = "Importing %d/%d: %s..." % [i + 1, deck_queue.size(), d_name]

		var res_info := {"status": "error", "name": ""}
		if is_arch:
			var d_resp: Dictionary = await _http_get_json("https://archidekt.com/api/decks/%s/" % d_id, headers, status_lbl)
			if bool(d_resp.get("ok", false)) and d_resp.get("data") is Dictionary:
				res_info = _cache_archidekt_deck_dict(d_id, d_resp["data"])
		else:
			var d_resp: Dictionary = await _http_get_json("https://api2.moxfield.com/v2/decks/all/%s" % d_id, headers, status_lbl)
			if not bool(d_resp.get("ok", false)) and int(d_resp.get("code", 0)) == 403:
				d_resp = await _http_get_json("https://api2.moxfield.com/v3/decks/all/%s" % d_id, headers, status_lbl)
			if bool(d_resp.get("ok", false)) and d_resp.get("data") is Dictionary:
				res_info = _cache_moxfield_deck_dict(d_id, d_resp["data"])

		var st := str(res_info.get("status", "error"))
		if st == "new":
			new_count += 1
			if refresh_callback.is_valid(): refresh_callback.call()
		elif st == "updated":
			updated_count += 1
			if refresh_callback.is_valid(): refresh_callback.call()
		elif st == "unchanged":
			unchanged_count += 1
		elif st == "unsupported_format":
			skipped_format_count += 1
		else:
			failed_count += 1
		if is_instance_valid(progress_bar):
			progress_bar.value = float(i + 1)
		if i + 1 < deck_queue.size() and not loader._bulk_cancel_requested:
			await engine.get_tree().create_timer(1.1).timeout

	loader._bulk_import_active = false
	if is_instance_valid(bulk_btn):
		bulk_btn.text = "IMPORT ALL"
		bulk_btn.disabled = false
	if is_instance_valid(status_lbl):
		var total_ok := new_count + updated_count + unchanged_count
		if loader._bulk_cancel_requested:
			status_lbl.text = "Cancelled. %d new, %d updated, %d unchanged." % [new_count, updated_count, unchanged_count]
			status_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.30, 1.0))
		else:
			var extra_notes: Array[String] = []
			if skipped_format_count > 0: extra_notes.append("%d non-EDH/cEDH/PEDH skipped" % skipped_format_count)
			if failed_count > 0: extra_notes.append("%d failed" % failed_count)
			var extra_str := (" (" + ", ".join(extra_notes) + ")") if not extra_notes.is_empty() else ""
			status_lbl.text = "Done for %s! %d new, %d updated, %d up-to-date%s." % [username, new_count, updated_count, unchanged_count, extra_str]
			status_lbl.add_theme_color_override("font_color", Color(0.45, 0.92, 0.55, 1.0) if total_ok > 0 else Color(1.0, 0.72, 0.30, 1.0))


func _on_archidekt_loaded_multi(res: int, code: int, body: PackedByteArray, deck_id: String, line_edit: LineEdit, import_btn: Button, refresh_callback: Callable, http_id: int) -> void:
	var req := instance_from_id(http_id)
	if req and is_instance_valid(req): req.queue_free()
	if res != HTTPRequest.RESULT_SUCCESS or code != 200:
		if is_instance_valid(import_btn):
			import_btn.text = "NO NET/PERM" if code == 0 else ("ERR %d" % code)
			import_btn.disabled = false
		return

	var json := JSON.new()
	var st_a := ""
	if json.parse(body.get_string_from_utf8()) == OK and json.get_data() is Dictionary:
		var res_a := _cache_archidekt_deck_dict(deck_id, json.get_data())
		st_a = str(res_a.get("status", ""))
		if refresh_callback.is_valid(): refresh_callback.call()
		if is_instance_valid(line_edit): line_edit.text = ""
	else:
		if is_instance_valid(import_btn):
			import_btn.text = "BAD JSON"
			import_btn.disabled = false
		return

	if is_instance_valid(import_btn):
		import_btn.text = "NOT EDH/PEDH" if st_a == "unsupported_format" else ("UPDATED" if st_a == "updated" else ("UP TO DATE" if st_a == "unchanged" else "IMPORT"))
		import_btn.disabled = false


func _on_moxfield_loaded_multi(res: int, code: int, body: PackedByteArray, deck_id: String, line_edit: LineEdit, import_btn: Button, refresh_callback: Callable, http_id: int) -> void:
	var req := instance_from_id(http_id)
	if req and is_instance_valid(req): req.queue_free()
	if res != HTTPRequest.RESULT_SUCCESS or code != 200:
		if is_instance_valid(import_btn):
			import_btn.text = "NO NET/PERM" if code == 0 else ("ERR %d" % code)
			import_btn.disabled = false
		return

	var json := JSON.new()
	var st_m := ""
	if json.parse(body.get_string_from_utf8()) == OK and json.get_data() is Dictionary:
		var res_m := _cache_moxfield_deck_dict(deck_id, json.get_data())
		st_m = str(res_m.get("status", ""))
		if refresh_callback.is_valid(): refresh_callback.call()
		if is_instance_valid(line_edit): line_edit.text = ""
	else:
		if is_instance_valid(import_btn):
			import_btn.text = "BAD JSON"
			import_btn.disabled = false
		return

	if is_instance_valid(import_btn):
		import_btn.text = "NOT EDH/PEDH" if st_m == "unsupported_format" else ("UPDATED" if st_m == "updated" else ("UP TO DATE" if st_m == "unchanged" else "IMPORT"))
		import_btn.disabled = false


func _import_plain_text_decklist(raw_text: String, line_edit: LineEdit, import_btn: Button, refresh_callback: Callable) -> void:
	var cards_array := []
	var attractions_array := []
	var commander := ""
	var in_cmd_section := false
	var in_attr_section := false
	var line_rx := MagicRules.rx("^(\\d+)x?\\s+([^(\\r\\n]+?)(?:\\s+\\(([A-Za-z0-9]+)\\)\\s+(\\S+))?(?:\\s+\\*([FE])\\*)?$")
	for raw_line in raw_text.split("\n"):
		var l := raw_line.strip_edges()
		if l.is_empty(): continue
		var lower := l.to_lower()
		if lower.begins_with("commander"):
			in_cmd_section = true
			in_attr_section = false
			continue
		if lower.begins_with("attraction"):
			in_cmd_section = false
			in_attr_section = true
			continue
		if lower.begins_with("deck") or lower.begins_with("mainboard") or lower.begins_with("sideboard"):
			in_cmd_section = false
			in_attr_section = false
			continue
		var m := line_rx.search(l)
		if m:
			var qty := m.get_string(1).to_int()
			var c_name := m.get_string(2).strip_edges()
			var s_set := m.get_string(3).strip_edges().to_lower()
			var s_cn := m.get_string(4).strip_edges()
			var foil_tag := m.get_string(5).strip_edges().to_upper()
			var entry := {"name": c_name, "quantity": qty}
			if not s_set.is_empty(): entry["set"] = s_set
			if not s_cn.is_empty(): entry["collector_number"] = s_cn
			if foil_tag == "F" or foil_tag == "E": entry["is_foil"] = true
			if in_attr_section:
				attractions_array.append(entry)
			else:
				cards_array.append(entry)
			if in_cmd_section:
				commander = c_name if commander.is_empty() else (commander + " | " + c_name)
	if cards_array.is_empty():
		if is_instance_valid(import_btn):
			import_btn.text = "EMPTY LIST"
			import_btn.disabled = false
		return
	if commander.is_empty():
		commander = str(cards_array[0].get("name", ""))
	var deck_name := "Imported (%s)" % commander.split(" | ")[0]
	var cache_key := "text_" + str(Time.get_unix_time_from_system())
	var cache := _load_deck_cache()
	var new_deck := {"deckName": deck_name, "commander": commander, "cards": cards_array, "attractions": attractions_array}
	cache[cache_key] = new_deck
	_save_deck_cache(cache)
	var val_res := validate_commander_deck(new_deck)
	if not bool(val_res.get("valid", true)) and engine and engine.hud_manager and engine.hud_manager.has_method("show_toast"):
		engine.hud_manager.show_toast("Deck Warning: " + str(val_res.get("summary", "")), Color(1.0, 0.72, 0.25, 1.0))
	if refresh_callback.is_valid(): refresh_callback.call()
	if is_instance_valid(line_edit): line_edit.text = ""
	if is_instance_valid(import_btn):
		import_btn.text = "IMPORT"
		import_btn.disabled = false

