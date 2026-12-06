class_name AgentVoice
extends RefCounted
## Each agent's lock-in line ("Fire up!", "You can't hide."...). One short OGG per agent.

const DIR := "res://assets/audio/voices/"
const VOLUME_DB := -1.0

static var _cache := {}


static func stream(agent_id: String) -> AudioStream:
	if not _cache.has(agent_id):
		var path := DIR + agent_id + ".ogg"
		_cache[agent_id] = load(path) if ResourceLoader.exists(path) else null
	return _cache[agent_id]


## Seconds the line runs (0 when the agent has no voice file).
static func length(agent_id: String) -> float:
	var s := stream(agent_id)
	return s.get_length() if s != null else 0.0


## Plays the line on a throw-away player under `host`. Returns its length.
static func play(host: Node, agent_id: String, delay := 0.0) -> float:
	var s := stream(agent_id)
	if s == null or host == null or not host.is_inside_tree():
		return 0.0
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = VOLUME_DB
	p.bus = "Master"
	host.add_child(p)
	p.finished.connect(p.queue_free)
	if delay > 0.0:
		host.get_tree().create_timer(delay).timeout.connect(func():
			if is_instance_valid(p):
				p.play())
	else:
		p.play()
	return s.get_length()
