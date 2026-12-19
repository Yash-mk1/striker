extends Node
## Two-process rejoin test: a friend's connection drops mid-match, a bot takes over their slot,
## they tap REJOIN and get the slot back as it stands. Run a host and a client on the same machine:
##   godot --headless --path . res://tests/net_rejoin_test.tscn -- --role=host
##   godot --headless --path . res://tests/net_rejoin_test.tscn -- --role=client
## Each prints RESULT[role] {...} with "ok": true when every check passed.

var role := "host"
var results := {}
var failed: Array = []
var t0 := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			role = a.substr(7)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.2).timeout
	Settings.force_touch_ui = true
	t0 = Time.get_ticks_msec()
	if role == "host":
		await _host()
	else:
		await _client()


func _secs() -> float:
	return (Time.get_ticks_msec() - t0) / 1000.0


func check(c: bool, what: String) -> void:
	results[what] = c
	if not c:
		failed.append(what)


func _report() -> void:
	results["ok"] = failed.is_empty()
	print("RESULT[%s] %s" % [role, JSON.stringify(results)])
	get_tree().quit(0 if failed.is_empty() else 1)


func _wait_until(cond: Callable, limit: float) -> bool:
	var start := _secs()
	while not cond.call() and _secs() - start < limit:
		await get_tree().create_timer(0.2).timeout
	return cond.call()


func _host() -> void:
	Settings.player_name = "Host"
	check(Net.host_room() == OK, "room hosted")
	Net.settings["map"] = "foundry"   # (the test walks to Foundry spots; a room picks a random map by default)
	check(await _wait_until(func(): return Net.players.size() == 2, 40), "friend joined the room")
	if not failed.is_empty():
		_report()
		return
	Net.settings.side = "attack"
	Net.match_overrides = {"buy_time": 3.0, "round_end_time": 2.0, "round_time": 60.0}
	Net.start_match()
	check(await _wait_until(func(): return Net.cur_match != null and Net.cur_match.phase != MatchManager.Phase.WAITING, 60), "match started")
	var m: MatchManager = Net.cur_match
	var first_peer: int = Net.players.keys().filter(func(k): return k != 1)[0]
	var cs := m.stats_for_peer(first_peer)
	var body: BotCombatant = m.bodies[cs.id]
	results.slot = cs.id
	# The friend drops: a bot takes the slot and remembers whose it is.
	check(await _wait_until(func(): return cs.is_bot, 40), "a bot takes over when the friend drops")
	check(cs.left_name == "Friend" and body.controller == "ai", "the slot remembers the friend's name")
	cs.kills = 3                       # progress made while they were away stays theirs
	m.score = [2, 1]
	# They come back.
	check(await _wait_until(func(): return not cs.is_bot, 40), "the friend gets the slot back")
	check(cs.peer != first_peer and cs.peer > 1, "under their new connection")
	check(cs.display_name == "Friend" and cs.left_name == "", "with their own name again")
	check(body.controller == "remote", "the bot hands the body back to their phone")
	check(m.stats_for_peer(cs.peer) == cs and cs.kills >= 3, "same slot: kills kept")
	# Their phone drives the body again.
	var p0 := body.global_position
	await get_tree().create_timer(6.0).timeout
	results.moved_after_rejoin = snappedf(body.global_position.distance_to(p0), 0.1)
	check(body.global_position.distance_to(p0) > 1.0 or not body.health.alive, "their movement reaches the host again")
	# A stranger can't take a slot mid-match.
	check(m.left_slot_for("Somebody Else") == null, "only the same name can rejoin a slot")
	await get_tree().create_timer(4.0).timeout
	_report()


func _client() -> void:
	Settings.player_name = "Friend"
	Net.join_ip("127.0.0.1")
	check(await _wait_until(func(): return Net.online and Net.players.has(Net.my_peer()), 20), "joined the room")
	check(await _wait_until(func(): return Net.cur_match != null and Net.cur_match.phase != MatchManager.Phase.WAITING, 60), "match loaded")
	if not failed.is_empty():
		_report()
		return
	var m: MatchManager = Net.cur_match
	var my_id := m.human_stats.id
	var first_match := m.get_instance_id()
	await get_tree().create_timer(6.0).timeout
	# The connection drops (as when Wi-Fi blips): back to the lobby with REJOIN on offer.
	Net._end_session("Connection lost.")
	await get_tree().create_timer(1.0).timeout
	check(Net.dropped_from_match and Net.last_host_ip == "127.0.0.1", "the lobby offers REJOIN THE MATCH")
	await get_tree().create_timer(5.0).timeout
	# Tap REJOIN.
	Net.join_ip(Net.last_host_ip)
	var back := [false]
	check(await _wait_until(func(): return Net.cur_match != null and Net.cur_match.get_instance_id() != first_match and Net.cur_match.human != null, 40), "rejoining loads the match again")
	if Net.cur_match == null or Net.cur_match.human == null:
		_report()
		return
	var m2: MatchManager = Net.cur_match
	m2.announce.connect(func(t, _c): if str(t) == "BACK IN THE MATCH": back[0] = true)
	check(await _wait_until(func(): return back[0] or m2.round_no > 0, 30), "picked up the match in progress")
	await get_tree().create_timer(1.0).timeout
	check(m2.human_stats.id == my_id, "same slot as before (id %d)" % my_id)
	check(m2.round_no >= 1 and m2.phase != MatchManager.Phase.WAITING, "at the current round, not waiting for a start")
	check(m2.score == [2, 1] or m2.score[0] + m2.score[1] >= 3, "the score is the match's real score")
	check(m2.human_stats.kills >= 3, "your kills from while you were away are there")
	results.alive = m2.human_stats.alive
	# Comms over the network: ask for backup; the host's bots on our team answer, and we see it.
	m2.request_comm("help", m2.human.global_position)
	var got_ack := func(): return m2.comm_chat.any(func(c): return c.id == "ok" and c.by != "Friend")
	check(await _wait_until(got_ack, 8), "comms reach the host and the bots' answers come back")
	# Walk so the host sees us move.
	PlayerInput.move = Vector2(0, 1)
	await get_tree().create_timer(6.0).timeout
	PlayerInput.move = Vector2.ZERO
	_report()
