extends Node
## The player's account on the server (Supabase). It owns the Core Bits and the skins: the server pays each match and
## rolls each crate (server/schema.sql). First start signs in as a guest, without asking anything. Settings > Profile >
## SAVE WITH GOOGLE ties that same account to a Google one, so it can be loaded on another phone (link_google, load_google).
## Playing never needs it. Offline (or on a hotspot) matches are kept in user://online.json and paid at the next
## connection; only opening a crate needs internet.

signal changed                               # balance, skins or connection changed

const PATH := "user://online.json"
const URL := "https://zwnrwzzfsbwxpkihikow.supabase.co"
## The publishable key: made to ship inside apps. All it allows is what server/schema.sql allows.
const KEY := "sb_publishable_eXUZpcOTL9ReFDwDzvZspg_2EI1aj16"
const RETRY := 45.0                          # seconds between tries while something waits to be sent
const BATCH := 50                            # matches per call (the server reads no more)
const QUEUE_MAX := 500

const OFFLINE := "No internet. Connect to open crates."
const LINK_SECONDS := 300.0                   # how long the browser may take
const NOT_YET := "Google saving isn't switched on yet."
const CANCELLED := "Nothing was changed."
const FAILED := "The server didn't answer. Try again in a moment."

var url := URL
var path := PATH
## Off in headless runs, so the test suites never make accounts.
var enabled := DisplayServer.get_name() != "headless"
var connected := false                       # did the last call get through?

var open_page := func(u: String): OS.shell_open(u)      # tests swap this
var linking := false                         # waiting for the browser
var _link_stop := false

var _d := {}                                 # {refresh, uid, email, linked, queue: [match], request: {crate, id}}
var _token := ""
var _token_until := 0.0
var _busy := false
var _wait := 1.5


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_file()


func load_file() -> void:
	_d = {"refresh": "", "uid": "", "email": "", "linked": false, "queue": [], "request": {}}
	_token = ""
	if FileAccess.file_exists(path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			_d.merge(parsed, true)


func save_file() -> void:
	# Written next to the old file and swapped in, so a crash half-way can't lose the account.
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(_d))
	f.close()
	DirAccess.rename_absolute(path + ".new", path)


func _process(dt: float) -> void:
	if not enabled or _busy:
		return
	_wait -= dt
	if _wait <= 0.0:
		_wait = RETRY
		if not connected or not _d.queue.is_empty() or not _d.linked:
			sync()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED:
		_wait = minf(_wait, 1.0)


# ------------------------------------------------------------------ what the game uses

## A finished match, as Career.record_match got it. `cb` is what it paid here; the server works it out again.
func add_match(m: Dictionary, cb: int) -> void:
	if not enabled:
		return
	var row := {"id": new_id(), "t": int(Time.get_unix_time_from_system()), "cb": cb}
	for k in ["mode", "map", "agent", "result", "rounds", "rounds_won", "kills", "deaths", "assists", "damage", "score",
			"first_bloods", "plants", "defuses", "mvp", "seconds", "place"]:
		if m.has(k):
			row[k] = m[k]
	_d.queue.append(row)
	while _d.queue.size() > QUEUE_MAX:
		_d.queue.pop_front()
	save_file()
	_wait = minf(_wait, 0.5)


## Core Bits of matches the server hasn't paid yet (already counted in Crates.coins()).
func pending() -> int:
	var n := 0
	for m in _d.queue:
		n += int(m.get("cb", 0))
	return n


## Sends what is waiting and takes over the server's balance and skins. True when it got through.
func sync() -> bool:
	if not enabled:
		return false
	while _busy:
		await get_tree().process_frame
	_busy = true
	var ok := await _sync()
	_busy = false
	_set_connected(ok)
	return ok


## Buys and opens a crate, then calls done({gun, finish, tier}) or done({error: text to show}).
## A callback, not an await: the shop may be closed before the answer comes. The skin is kept either way.
func open_crate(crate: String, done: Callable) -> void:
	while _busy:
		await get_tree().process_frame
	_busy = true
	var out := await _open(crate)
	_busy = false
	_set_connected(str(out.get("error", "")) not in [OFFLINE, FAILED])
	if done.is_valid():
		done.call(out)


# ------------------------------------------------------------------ Google

## The Google address this account is saved to, or "".
func email() -> String:
	return str(_d.get("email", ""))


func cancel_link() -> void:
	_link_stop = true


## Ties this account to a Google one. Returns {ok} | {exists: true} (that Google account already has its own IRONX
## progress: ask, then load_google) | {error: text to show}.
func link_google() -> Dictionary:
	if email() != "":
		return {"ok": true}
	if not await sync():                      # signs in, and pays every match first
		return {"error": "No internet. Connect to save your progress."}
	var got := await _browser(true)
	if got.has("code"):
		var r := await _post("/auth/v1/token?grant_type=pkce", {"auth_code": got.code, "code_verifier": got.verifier}, false)
		if _is_session(r) and str(r.data.get("user", {}).get("id", "")) == str(_d.uid):
			_take_session(r.data)
	elif "already" in str(got):
		return {"exists": true}
	# The link itself happens on the server. Even if the code got lost on the way back, a renewed session knows.
	if email() == "" and not got.has("fatal"):
		_token = ""
		await sync()
	changed.emit()
	if email() != "":
		return {"ok": true}
	return {"error": str(got.get("fatal", CANCELLED if got.is_empty() else FAILED))}


## Swaps this phone's account for the one saved to a Google account. The guest one is left behind (a copy of its
## sign-in stays in user://online_guest.json). Nothing changes unless a sign-in comes back.
func load_google() -> Dictionary:
	var got := await _browser(false)
	if not got.has("code"):
		return {"error": str(got.get("fatal", CANCELLED if got.is_empty() else FAILED))}
	var r := await _post("/auth/v1/token?grant_type=pkce", {"auth_code": got.code, "code_verifier": got.verifier}, false)
	if not _is_session(r):
		return {"error": FAILED}
	var user: Dictionary = r.data.get("user", {})
	# Another Google account was picked this time, one without progress: stay with what this phone has.
	var born := Time.get_unix_time_from_datetime_string(str(user.get("created_at", "")).left(19))
	if born > 0 and Time.get_unix_time_from_system() - born < 180.0:
		return {"error": "That Google account has no IRONX progress. Pick the one you saved with."}
	while _busy:
		await get_tree().process_frame
	var f := FileAccess.open(path.replace(".json", "_guest.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_d))
		f.close()
	# linked: the phone's own CB and skins are never added to the account that is loaded.
	_d = {"refresh": "", "uid": "", "email": "", "linked": true, "queue": [], "request": {}}
	_take_session(r.data)
	if not await sync():
		changed.emit()
		return {"error": "Signed in. Your progress loads at the next connection."}
	return {"ok": true}


## Opens Google's page and waits for the answer: {code, verifier}, {error...}, {fatal: text}, or {} (given up).
func _browser(link: bool) -> Dictionary:
	if linking:
		return {"fatal": "Already waiting for your browser."}
	linking = true
	_link_stop = false
	var g := GoogleLink.new()
	var out := {}
	if not g.open():
		out = {"fatal": "Couldn't start the sign-in. Close other copies of IRONX and try again."}
	else:
		var page := url + "/auth/v1/authorize?" + g.query()
		if link:
			var r := await _post("/auth/v1/user/identities/authorize?skip_http_redirect=true&" + g.query(), {}, true, HTTPClient.METHOD_GET)
			page = str(r.data.get("url", "")) if r.data is Dictionary else ""
			if page == "":
				push_warning("Online: Google linking refused (%d) %s" % [r.code, str(r.data).left(200)])
				out = {"fatal": NOT_YET if r.code >= 400 and r.code < 500 else FAILED}
		if out.is_empty():
			open_page.call(page)
			var until := Time.get_ticks_msec() + int(LINK_SECONDS * 1000.0)
			while g.take().is_empty() and not _link_stop and Time.get_ticks_msec() < until:
				await get_tree().process_frame
			out = g.take().duplicate()
			out.merge({"verifier": g.verifier} if out.has("code") else {})
			if out.has("error"):
				push_warning("Online: Google answered %s" % str(out).left(300))
	g.close()
	linking = false
	return out


# ------------------------------------------------------------------ calls

func _set_connected(ok: bool) -> void:
	connected = ok
	_wait = RETRY
	changed.emit()


func _sync() -> bool:
	if not await _sign_in():
		return false
	while true:
		var sent: Array = _d.queue.slice(0, BATCH)
		var body := {"p_name": Settings.player_name, "p_matches": sent}
		if not _d.linked:
			# The first time: what this phone already had. Matches still waiting are paid on their own.
			body["p_import"] = {"cb": maxi(0, Crates.coins() - pending()), "owned": Crates.data().owned}
		var r := await _post("/rest/v1/rpc/sync_player", body)
		if r.code != 200 or not (r.data is Dictionary) or not r.data.has("cb"):
			return false
		# (a match can have ended meanwhile: only what was sent leaves the queue)
		_d.queue = _d.queue.slice(sent.size())
		_d.linked = true
		save_file()
		_take(r.data)
		if _d.queue.is_empty() or sent.is_empty():
			return true
	return true


func _open(crate: String) -> Dictionary:
	if not await _sync():
		return {"error": OFFLINE}
	# The same request until it is answered: if the answer gets lost, asking again gives the same skin, paid once.
	if str(_d.request.get("crate", "")) != crate:
		_d.request = {"crate": crate, "id": new_id()}
		save_file()
	var r := await _post("/rest/v1/rpc/open_crate", {"p_crate": crate, "p_request": _d.request.id})
	if r.code != 200 or not (r.data is Dictionary):
		return {"error": FAILED}
	_d.request = {}
	save_file()
	if r.data.get("state") is Dictionary:
		_take(r.data.state)
	match str(r.data.get("error", "")):
		"":
			return {"gun": str(r.data.gun), "finish": str(r.data.finish), "tier": str(r.data.tier)}
		"cb":
			return {"error": "Not enough CB."}
		"owned":
			return {"error": "You own everything in this crate."}
	return {"error": FAILED}


func _take(state: Dictionary) -> void:
	Crates.take_server(int(state.cb) + pending(), state.get("owned", {}), int(state.get("opened", 0)))


## A valid session: the one in hand, a renewed one, or on the very first start a new guest.
func _sign_in() -> bool:
	if _token != "" and Time.get_unix_time_from_system() < _token_until:
		return true
	var r: Dictionary
	if str(_d.refresh) != "":
		r = await _post("/auth/v1/token?grant_type=refresh_token", {"refresh_token": _d.refresh}, false)
	else:
		r = await _post("/auth/v1/signup", {"data": {}}, false)
	# A refused renewal never makes a new guest by itself: that would swap the player's account for an empty one.
	if not _is_session(r):
		if r.code >= 400:
			push_warning("Online: sign-in refused (%d) %s" % [r.code, str(r.data).left(200)])
		return false
	_take_session(r.data)
	return true


func _is_session(r: Dictionary) -> bool:
	return r.code == 200 and r.data is Dictionary and str(r.data.get("access_token", "")) != ""


func _take_session(d: Dictionary) -> void:
	_token = str(d.access_token)
	_token_until = Time.get_unix_time_from_system() + float(d.get("expires_in", 3600)) - 90.0
	_d.refresh = str(d.refresh_token)
	var user: Dictionary = d.get("user", {})
	_d.uid = str(user.get("id", _d.uid))
	if user.has("email"):
		_d.email = str(user.email) if user.email != null else ""
	save_file()


func _post(where: String, body: Dictionary, signed := true, method := HTTPClient.METHOD_POST) -> Dictionary:
	var h := HTTPRequest.new()
	h.timeout = 12.0
	h.use_threads = true
	add_child(h)
	var heads := ["apikey: " + KEY, "Content-Type: application/json"]
	if signed:
		heads.append("Authorization: Bearer " + _token)
	var out := {"code": 0, "data": null}
	if h.request(url + where, heads, method, JSON.stringify(body) if method == HTTPClient.METHOD_POST else "") == OK:
		var r: Array = await h.request_completed
		if int(r[0]) == HTTPRequest.RESULT_SUCCESS:
			out.code = int(r[1])
			var j := JSON.new()
			if j.parse((r[3] as PackedByteArray).get_string_from_utf8()) == OK:
				out.data = j.data
	h.queue_free()
	if out.code == 401 and signed:
		_token = ""                            # sign in again next time
	return out


static func new_id() -> String:
	var b := Crypto.new().generate_random_bytes(16)
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	var h := b.hex_encode()
	return "-".join([h.substr(0, 8), h.substr(8, 4), h.substr(12, 4), h.substr(16, 4), h.substr(20)])
