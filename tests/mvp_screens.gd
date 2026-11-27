extends Node
## Screenshots of the MVP ceremony at the end of a match (xvfb).
const OUT := "user://shots_mvp/"
func _shot(n: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = true
	Settings.quality = 1
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "jett"}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(2.5).timeout
	var ms = get_tree().current_scene
	var m: MatchManager = ms.manager
	var i := 0
	for s in m.stats:
		s.kills = (i * 7) % 13 + 3
		s.deaths = (i * 5) % 9 + 2
		s.assists = i % 4
		s.score = s.kills * 150 + s.assists * 50 + 80 * i
		i += 1
	m.human_stats.kills = 21
	m.human_stats.score = 4100
	m.score = [8, 5]
	m.winner_team = m.human_stats.team
	m.phase = MatchManager.Phase.MATCH_END
	m.match_ended.emit(m._match_summary())
	var cer: MvpCeremony = null
	for i2 in 10:
		await get_tree().process_frame
		var found := get_tree().root.find_children("*", "MvpCeremony", true, false)
		if not found.is_empty():
			cer = found[0]
			break
	await _shot("01_flash")
	for step in [[1.0, "02_intro"], [2.4, "03_cards"]]:
		while cer._idx == 0 and cer._t < step[0]:
			await get_tree().process_frame
		await _shot(step[1])
	while cer._idx == 0:
		await get_tree().process_frame
	while cer._t < 3.0:
		await get_tree().process_frame
	await _shot("04_team_mvp")
	while is_instance_valid(cer):
		await get_tree().process_frame
	await _shot("05_scoreboard")
	get_tree().quit()
