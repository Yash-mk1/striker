"""Stand-in for Supabase in tests/online_tests.gd: guest sign-in in memory, RPCs run the real server/schema.sql in a
local Postgres (psql). Usage: python3 tests/fake_supabase.py <port> <psql conninfo>
POST /test {"down": bool, "lose": n, "sql": "..."}: go offline, lose the next n answers after doing the work, run SQL."""
import http.server, json, subprocess, sys, uuid

PORT, DB = int(sys.argv[1]), sys.argv[2]
refresh, access, mode = {}, {}, {"down": False, "lose": 0, "signups": 0}


def sql(q, uid=None):
    pre = [] if uid is None else ["-c", "set role authenticated", "-c", f"set request.jwt.claim.sub='{uid}'"]
    r = subprocess.run(["psql", DB, "-qAtX", "-v", "ON_ERROR_STOP=1", *pre, "-c", q], capture_output=True, text=True)
    return r.returncode, r.stdout.strip() or r.stderr


def lit(v):
    return "null" if v is None else "'" + (v if isinstance(v, str) else json.dumps(v)).replace("'", "''") + "'"


class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass

    def send(self, code, body):
        b = body.encode()
        self.send_response(code); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)

    def session(self, uid):
        a, r = uuid.uuid4().hex, uuid.uuid4().hex
        access[a], refresh[r] = uid, uid
        self.send(200, json.dumps({"access_token": a, "refresh_token": r, "expires_in": 3600, "user": {"id": uid}}))

    def do_POST(self):
        d = json.loads(self.rfile.read(int(self.headers["Content-Length"])) or "{}")
        if self.path == "/test":
            out = sql(d.pop("sql"))[1] if "sql" in d else ""
            mode.update(d)
            return self.send(200, json.dumps({"out": out, "signups": mode["signups"]}))
        if mode["down"]:
            return self.connection.close()
        if self.path == "/auth/v1/signup":
            uid = str(uuid.uuid4()); mode["signups"] += 1
            sql(f"insert into auth.users values ('{uid}')")
            return self.session(uid)
        if self.path.startswith("/auth/v1/token"):
            uid = refresh.pop(d["refresh_token"], None)
            return self.session(uid) if uid else self.send(400, '{"error_code": "refresh_token_not_found"}')
        uid = access.get(self.headers.get("Authorization", "")[7:])
        if not uid:
            return self.send(401, "{}")
        fn = self.path.rsplit("/", 1)[1]
        code, out = sql(f"select public.{fn}(" + ", ".join(f"{k} => {lit(v)}" for k, v in d.items()) + ")", uid)
        if mode["lose"]:
            mode["lose"] -= 1
            return self.connection.close()
        self.send(200 if code == 0 else 400, out)


http.server.ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
