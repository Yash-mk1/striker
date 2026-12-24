extends Node
## The account on the server: guest sign-in, bringing over the phone's progress, offline matches, server crates, lost answers.
## Never talks to the real server. Without FAKE_SUPABASE only the price/odds/skin comparison runs. Full run:
##   python3 tests/fake_supabase.py 8099 "postgresql://postgres@localhost/ironx_test" &     (a database with server/schema.sql)
##   FAKE_SUPABASE=http://127.0.0.1:8099 godot --headless --path . res://tests/online_tests.tscn

var _passed := 0
var _failed := 0
var _section := ""
var _server := OS.get_environment("FAKE_SUPABASE")


func _ready() -> void:
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.2).timeout
	_schema_tests()
	check(not Online.enabled, "headless runs never touch the real server")
	check(GoogleLink.parse("GET /ironx?code=a-b%2Fc HTTP/1.1") == {"code": "a-b/c"} and GoogleLink.parse("GET /favicon.ico HTTP/1.1").is_empty() \
		and GoogleLink.parse("GET /other?code=x HTTP/1.1").is_empty(), "only Google's answer is read, nothing else that knocks")
	if _server != "":
		await _server_tests()
	print("\n==== %d passed, %d failed ====" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func section(n: String) -> void:
	_section = n
	print("\n-- %s" % n)


func check(c: bool, what: String) -> void:
	if c:
		_passed += 1
		print("  PASS  %s" % what)
	else:
		_failed += 1
		print("  FAIL  [%s] %s" % [_section, what])


func _schema_tests() -> void:
	section("The server's prices, odds and skins are the game's")
	var sql := FileAccess.get_file_as_string("res://server/schema.sql")
	var data := sql.substr(sql.rfind("-- data"))
	var guns := true
	for g in GunSkins.guns():
		guns = guns and ("('%s')" % g) in data
	check(guns and data.count("')") >= GunSkins.guns().size(), "all %d guns" % GunSkins.guns().size())
	var skins := 0
	var missing := []
	for f in GunSkins.ORDER:
		if GunSkins.rarity(f) != "":
			skins += 1
			if not ("('%s', '%s')" % [f, GunSkins.rarity(f)]) in data:
				missing.append(f)
	check(missing.is_empty(), "all %d crate skins %s" % [skins, missing])
	var ok := true
	for c in Crates.CRATES:
		ok = ok and ("('%s', %d)" % [c, Crates.CRATES[c].price]) in data
		for t in Crates.CRATES[c].odds:
			ok = ok and ("('%s', '%s', %d)" % [c, t, Crates.CRATES[c].odds[t]]) in data
	check(ok, "crate prices and odds")


func _test(d: Dictionary) -> Dictionary:
	var h := HTTPRequest.new()
	add_child(h)
	h.request(_server + "/test", [], HTTPClient.METHOD_POST, JSON.stringify(d))
	var r: Array = await h.request_completed
	h.queue_free()
	return JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())


func _open(crate: String) -> Dictionary:
	var box := []
	Online.open_crate(crate, func(g): box.append(g))
	while box.is_empty():
		await get_tree().process_frame
	return box[0]


func _play(m: Dictionary) -> int:
	var r := Career.record_match(m)
	Online.add_match(m, int(r.xp))
	return int(r.xp)


func _server_tests() -> void:
	section("Server account")
	for p in ["user://on_test.json", "user://on_crates.json", "user://on_career.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var saved: Dictionary = Settings.gun_skins.duplicate()
	Settings.gun_skins = {}
	Career.path = "user://on_career.json"
	Career.reset()
	Crates.path = "user://on_crates.json"
	Crates.load_file()
	Crates._d.coins = 4200
	Crates.grant("raptor", "marine")
	Online.path = "user://on_test.json"
	Online.url = _server
	Online.load_file()
	Online.set_process(false)
	Online.enabled = true
	var m := {"mode": "standard", "map": "x", "agent": "aria", "ffa": false, "result": "W", "rounds": 13, "rounds_won": 13, "kills": 20,
		"deaths": 3, "assists": 5, "plants": 2, "defuses": 1, "mvp": true, "seconds": 1500, "damage": 3000, "score": 5000}
	# Offline first
	await _test({"down": true})
	var xp := _play(m)
	check(Crates.coins() == 4200 + xp, "offline a match still pays on the phone (+%d)" % xp)
	check(not await Online.sync() and Online._d.queue.size() == 1, "it waits to be sent")
	var got := await _open("common")
	check(got.get("error") == Online.OFFLINE and Crates.coins() == 4200 + xp, "a crate needs internet, and nothing is taken")
	# Connected
	await _test({"down": false})
	check(await Online.sync() and Online._d.linked and Online._d.queue.is_empty(), "back online: signed in as a guest, match sent")
	check(Crates.coins() == 4200 + xp, "the server pays the same for it (%d)" % Crates.coins())
	check(Crates.owns("raptor", "marine"), "the skins came along")
	var others := [{"mode": "deathmatch", "ffa": true, "result": "W", "kills": 30, "rounds": 1, "place": 1},
		{"mode": "swiftplay", "ffa": false, "result": "L", "kills": 7, "assists": 2, "rounds": 9, "defuses": 1},
		{"mode": "blitz", "ffa": false, "result": "D", "kills": 0, "rounds": 7}]
	var sum := 0
	for o in others:
		sum += _play(o.merged({"mvp": false, "map": "y", "agent": "deon", "deaths": 1, "assists": 0, "plants": 0, "defuses": 0}))
	await Online.sync()
	check(Crates.coins() == 4200 + xp + sum, "every mode pays the same on the server (+%d)" % sum)
	# Lost answers
	_play(m)
	await _test({"lose": 1})
	check(not await Online.sync() and Online._d.queue.size() == 1, "an answer that gets lost keeps the match waiting")
	await Online.sync()
	var had := Crates.coins()
	check(had == 4200 + 2 * xp + sum, "sent twice, paid once")
	got = await _open("rare")
	check(got.has("gun") and Crates.owns(got.gun, got.finish) and Crates.coins() == had - 900, "a crate: paid and yours (%s)" % got)
	await Online.sync()
	Online._d.request = {}
	had = Crates.coins()
	Online._d.request = {"crate": "common", "id": Online.new_id()}
	Online._token_until = Time.get_unix_time_from_system() + 999
	var id: String = Online._d.request.id
	var lost := await Online._post("/rest/v1/rpc/open_crate", {"p_crate": "common", "p_request": id})
	got = await _open("common")
	check(got.finish == lost.data.finish and got.gun == lost.data.gun and Crates.coins() == had - 400, "asking again after a lost answer: same skin, paid once")
	# Next start: same account
	var uid: String = Online._d.uid
	Online.load_file()
	await Online.sync()
	check(Online._d.uid == uid and int((await _test({})).signups) == 1, "the next start is the same player")
	# Refused renewal must not make an empty account
	Online.load_file()
	var good: String = Online._d.refresh
	Online._d.refresh = "bad"
	had = Crates.coins()
	check(not await Online.sync() and int((await _test({})).signups) == 1 and Crates.coins() == had, "a refused sign-in never replaces the account")
	Online._d.refresh = good
	await Online.sync()
	# Tampering with the phone's file changes nothing for long
	Crates._d.coins = 999999
	Crates._d.owned = {"raptor": ["galaxy"]}
	await Online.sync()
	check(Crates.coins() == had and not Crates.owns("raptor", "galaxy"), "an edited save file is corrected by the server")
	# The shop
	await _test({"sql": "update public.wallets set cb = 3500"})
	await Online.sync()
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await get_tree().create_timer(0.5).timeout
	var shop: ShopPanel = get_tree().current_scene.open_shop()
	await get_tree().create_timer(0.5).timeout
	shop.show_crate("legendary")
	shop.open_crate()
	shop.open_crate()
	await get_tree().create_timer(6.0).timeout
	check(not shop.drop.is_empty() and Crates.coins() == 0, "SHOP opens on the server, a double tap pays once (%s)" % shop.drop)
	await _test({"sql": "update public.wallets set cb = 400"})
	await Online.sync()
	shop.show_crate("common")
	await _test({"down": true})
	shop.open_crate()
	await get_tree().create_timer(1.0).timeout
	var tip := shop.find_child("Tip", true, false) as Label
	check(tip.text == Online.OFFLINE and not (shop.find_child("OpenButton", true, false) as Button).disabled, "offline the shop says so and can be tried again")
	await _test({"down": false})
	shop.open_crate()
	shop.queue_free()                          # closed before the answer
	await get_tree().create_timer(1.5).timeout
	check(Crates.coins() == 0 and int((await _test({"sql": "select count(*) from public.crate_opens"})).out) == 4, "closing the shop mid-way keeps the skin")
	await _google_tests()
	Online.enabled = false
	Settings.gun_skins = saved
	Settings.save_settings()


## The phone's browser: follows the redirects back into the game.
func _browse(u: String) -> void:
	var h := HTTPRequest.new()
	h.use_threads = true
	add_child(h)
	h.request(u)
	var r: Array = await h.request_completed
	_page = (r[3] as PackedByteArray).get_string_from_utf8()
	h.queue_free()


var _page := ""


func _google_tests() -> void:
	section("Save with Google")
	Online.open_page = _browse
	await _test({"sql": "update public.wallets set cb = 700"})
	await Online.sync()
	var uid: String = Online._d.uid
	await _test({"nogoogle": true})
	var r := await Online.link_google()
	check(r.get("error") == Online.NOT_YET and Online._d.uid == uid, "before the server allows Google it says so")
	await _test({"nogoogle": false})
	# The player closes the browser
	Online.open_page = func(_u): Online.cancel_link()
	r = await Online.link_google()
	check(r.get("error") == Online.CANCELLED and Online.email() == "" and not Online.linking, "cancelling changes nothing")
	Online.open_page = _browse
	r = await Online.link_google()
	check(r.has("ok") and Online.email() == "a@gmail.com" and Online._d.uid == uid and Crates.coins() == 700, "the guest is saved to Google: same player, same CB")
	check("Switch back to IRONX" in _page, "the browser says to go back to the game")
	Online.load_file()
	await Online.sync()
	check(Online.email() == "a@gmail.com" and Online._d.uid == uid, "and still is after a restart")
	var skins := JSON.stringify(Crates.data().owned)
	# A new phone: a fresh guest with its own CB
	var fresh := func(cb: int):
		Online.path = "user://on_test2.json"
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Online.path))
		Online.load_file()
		Crates._d.coins = cb
		Crates._d.owned = {"wasp": ["jet_black"]}
	fresh.call(50)
	await Online.sync()
	var guest: String = Online._d.uid
	r = await Online.link_google()
	check(r.get("exists", false) and Online._d.uid == guest and Crates.coins() == 50, "that Google account already has progress: it asks, nothing changes yet")
	await _test({"google": "new@gmail.com"})
	r = await Online.load_google()
	check(r.has("error") and Online._d.uid == guest and Crates.coins() == 50, "picking another, empty Google account keeps this phone's progress")
	await _test({"google": "a@gmail.com"})
	r = await Online.load_google()
	check(r.has("ok") and Online._d.uid == uid and Crates.coins() == 700, "loading it brings the saved player back (%d CB)" % Crates.coins())
	check(JSON.stringify(Crates.data().owned) == skins and not Crates.owns("wasp", "jet_black") or "jet_black" in skins, "with its skins, and none of the guest's are added")
	check(FileAccess.file_exists("user://on_test2_guest.json"), "the guest's sign-in is kept as a copy")
	# The code gets lost on the way back (Android closed the game): the next renewal finds out
	fresh.call(60)
	await _test({"google": "c@gmail.com"})
	Online.open_page = func(u):
		var h := HTTPRequest.new()
		h.max_redirects = 0
		add_child(h)
		h.request(u)
		await h.request_completed
		Online.cancel_link()
	r = await Online.link_google()
	check(r.has("ok") and Online.email() == "c@gmail.com", "a lost answer is noticed: it is saved all the same")
	# In Settings
	var st := SettingsScreen.open(get_tree().root, "Profile")
	await get_tree().process_frame
	check(not (st.find_child("Google", true, false) as Button).visible and "c@gmail.com" in (st.find_child("State", true, false) as Label).text, "Settings > Profile shows where it is saved")
	st.queue_free()
	fresh.call(70)
	await _test({"google": "a@gmail.com"})
	Online.open_page = _browse
	st = SettingsScreen.open(get_tree().root, "Profile")
	await get_tree().process_frame
	(st.find_child("Google", true, false) as Button).pressed.emit()
	await get_tree().create_timer(2.5).timeout
	check((st.find_child("Ask", true, false) as Control).visible and "70" in (st.find_child("State", true, false) as Label).text, "and asks before leaving this phone's progress behind")
	(st.find_child("Load", true, false) as Button).pressed.emit()
	await get_tree().create_timer(2.5).timeout
	check(Online._d.uid == uid and "a@gmail.com" in (st.find_child("State", true, false) as Label).text, "LOAD IT works from there")
	st.queue_free()
