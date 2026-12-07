extends Node
## Map marker: your team's bots answer it, the plan leaves them alone for a while, removing it frees them.
## Run: godot --headless --fixed-fps 60 --audio-driver Dummy --path . tests/marker_tests.tscn

var _passed := 0
var _failed := 0


func check(cond: bool, what: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  %s" % what)
	else:
		_failed += 1
		print("  FAIL  %s" % what)


func _ready() -> void:
	await get_tree().process_frame
	var root := Node3D.new()
	add_child(root)
	var m := MatchManager.new()
	root.add_child(m)
	m.setup({"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "aria",
		"overrides": {"buy_time": 0.2}})
	for i in 40:
		await get_tree().physics_frame
	var team := m.human_stats.team
	var spot := Vector3(-31, 0, 12)
	var acks: Array = []
	m.marker_ack.connect(func(t): acks.append(t))
	MapMarker.clear()
	m.request_marker(spot, false)
	var marked := 0
	for b in m.ai[team].bots():
		if b.order.get("tag") == "marker":
			marked += 1
	var bots_on_it: Array = []
	for c in m.team_bodies(team):
		if c is BotCombatant and c.order.get("tag") == "marker":
			bots_on_it.append(c)
	check(bots_on_it.size() == 2, "the two closest teammates answer the marker (%d)" % bots_on_it.size())
	check(marked == 0, "the plan no longer manages the bots that answered")
	check(acks.size() == 1 and "moving to" in str(acks[0]), "you are told who is coming: %s" % str(acks[0] if acks.size() else ""))
	for b in bots_on_it:
		check(not b.stats.has_spike, "a Core carrier is never pulled off the plan")
		check(Vector2(b.order.pos.x - spot.x, b.order.pos.z - spot.z).length() < 3.0, "%s heads for the spot" % b.stats.display_name)
	for i in 120:
		await get_tree().physics_frame
	var still := 0
	for b in bots_on_it:
		if b.order.get("tag") == "marker":
			still += 1
	check(still == bots_on_it.size(), "the team plan does not take them back while the marker stands")
	m.request_marker(Vector3.ZERO, true)
	m.ai[team].think(30.0, 60.0)
	var freed := 0
	for b in bots_on_it:
		if b.order.get("tag") != "marker":
			freed += 1
	check(freed == bots_on_it.size(), "removing the marker puts them back on the plan")
	# Out-of-bounds taps are pulled onto the map; another team's bots are never sent.
	m.place_marker(team, Vector3(500, 0, -500), "Sam", false, 99)
	var other_team_marked := 0
	for c in m.team_bodies(1 - team):
		if c is BotCombatant and c.order.get("tag") == "marker":
			other_team_marked += 1
	check(other_team_marked == 0, "the other team never hears it")
	check(MapMarker.active and FoundryMap.BOUNDS.grow(0.01).has_point(Vector2(MapMarker.pos.x, MapMarker.pos.z)),
		"a far-off marker is clamped onto the map")
	print("\n==== %d passed, %d failed ====" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)
