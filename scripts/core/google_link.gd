class_name GoogleLink
extends RefCounted
## The return trip of a Google sign-in. Google's page opens in the phone's browser; when it is done, the browser is sent
## to a tiny server inside the game (this phone only) with a one-time code. It runs on its own thread, because Android
## stops the game's frames while the browser is in front. The code is useless without `verifier`, which never leaves
## the game (OAuth with PKCE), so another app listening in can't take the account.

const PORT := 47811
const BACK := "http://127.0.0.1:47811/ironx"          # allowed in Supabase: Authentication > URL Configuration

var verifier := ""
var answer := {}                                     # what came back: {code} or {error, error_code, error_description}
var _server := TCPServer.new()
var _thread: Thread
var _mutex := Mutex.new()
var _stop := false


static func _b64url(b: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(b).replace("+", "-").replace("/", "_").replace("=", "")


## False when the port is taken (a second copy of the game).
func open() -> bool:
	verifier = _b64url(Crypto.new().generate_random_bytes(48))
	if _server.listen(PORT, "127.0.0.1") != OK:
		return false
	_thread = Thread.new()
	return _thread.start(_serve) == OK


## The query every sign-in address needs.
func query() -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(verifier.to_utf8_buffer())
	return "provider=google&redirect_to=%s&code_challenge=%s&code_challenge_method=s256&prompt=select_account" % [
		BACK.uri_encode(), _b64url(h.finish())]


func take() -> Dictionary:
	_mutex.lock()
	var a := answer
	_mutex.unlock()
	return a


func close() -> void:
	_mutex.lock()
	_stop = true
	_mutex.unlock()
	if _thread and _thread.is_started():
		_thread.wait_to_finish()
	_server.stop()


func _serve() -> void:
	while true:
		_mutex.lock()
		var stop := _stop
		_mutex.unlock()
		if stop:
			return
		if _server.is_connection_available():
			_answer(_server.take_connection())
		else:
			OS.delay_msec(60)


func _answer(c: StreamPeerTCP) -> void:
	var text := ""
	var until := Time.get_ticks_msec() + 2000
	while not "\r\n\r\n" in text and Time.get_ticks_msec() < until and text.length() < 16384:
		c.poll()
		if c.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return                                     # (browsers open spare connections and drop them)
		var n := c.get_available_bytes()
		if n > 0:
			text += (c.get_data(n)[1] as PackedByteArray).get_string_from_utf8()
		else:
			OS.delay_msec(15)
	var got := parse(text.get_slice("\r\n", 0))
	var page := "404 Not Found"
	var body := ""
	if not got.is_empty():
		page = "200 OK"
		var good: bool = got.has("code") or "already" in str(got)
		body = "<!doctype html><meta name=viewport content='width=device-width'><title>IRONX</title>" \
			+ "<body style='margin:0;height:100vh;display:grid;place-items:center;background:#0b0d16;color:#fff;font:20px sans-serif;text-align:center'>" \
			+ "<div><h1 style='color:#ff4554;letter-spacing:4px'>IRONX</h1><p>%s</p></div>" % ("Done. Switch back to IRONX." if good else "That didn't work. Switch back to IRONX and try again.")
	var bytes := body.to_utf8_buffer()
	c.put_data(("HTTP/1.1 %s\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n" % [page, bytes.size()]).to_utf8_buffer())
	c.put_data(bytes)
	OS.delay_msec(120)
	c.disconnect_from_host()
	if not got.is_empty():
		_mutex.lock()
		if answer.is_empty():
			answer = got
		_mutex.unlock()


## "GET /ironx?code=abc HTTP/1.1" -> {code: "abc"}; anything else -> {}
static func parse(line: String) -> Dictionary:
	var p := line.split(" ")
	if p.size() < 2 or p[0] != "GET" or not p[1].begins_with("/ironx?"):
		return {}
	var out := {}
	for kv in p[1].get_slice("?", 1).get_slice("#", 0).split("&", false):
		out[kv.get_slice("=", 0)] = kv.substr(kv.find("=") + 1).replace("+", " ").uri_decode()
	return out if out.has("code") or out.has("error") else {}
