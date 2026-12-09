#!/bin/bash
# Self-check against a fake Claude app folder and throwaway Keychain items. Never touches your real login.
set -euo pipefail
cd "$(dirname "$0")"
T=$(mktemp -d); trap 'rm -rf "$T"; security delete-generic-password -s "$KC" -a "$USER" >/dev/null 2>&1 || true
  for a in a b c; do security delete-generic-password -s "$STORE" -a $a >/dev/null 2>&1 || true; done' EXIT
export CLAUDE_SWITCH_DIR=$T/profiles CLAUDE_SWITCH_APP=$T/app CLAUDE_SWITCH_CLIJSON=$T/cli.json
export KC=cs-test-live-$$ STORE=cs-test-store-$$ CLAUDE_SWITCH_KC=cs-test-live-$$ CLAUDE_SWITCH_STORE=cs-test-store-$$
CS=./claude-switch; mkdir -p "$T/app/claude-code-sessions"
fail() { echo "FAIL $1"; exit 1; }

kcput() { security add-generic-password -U -s "$KC" -a "$USER" -w "$1"; }
kcget() { security find-generic-password -s "$KC" -a "$USER" -w 2>/dev/null | python3 -c "import json,sys;print(json.load(sys.stdin)$1)" 2>/dev/null || echo -; }
login() {  # simulate logging in to account $1 in the app and the CLI (connector logins = "mcp-shared")
  rm -f "$T/app/Cookies"; sqlite3 "$T/app/Cookies" "create table c(v); insert into c values('$1');"
  echo "{\"locale\":\"en\",\"oauth:tokenCache\":\"tok-$1\",\"lastKnownAccountUuid\":\"uuid-$1\"}" > "$T/app/config.json"
  echo "{\"keep\":1,\"oauthAccount\":{\"emailAddress\":\"$1@x\"}}" > "$T/cli.json"
  kcput "{\"claudeAiOauth\":{\"t\":\"cli-$1\"},\"mcpOAuth\":{\"m\":\"mcp-shared\"}}"
  mkdir -p "$T/app/claude-code-sessions/uuid-$1/org"; echo "{}" > "$T/app/claude-code-sessions/uuid-$1/org/chat-$1.json"
}
live() { echo "$(sqlite3 "$T/app/Cookies" 'select v from c' 2>/dev/null || echo -)/$(kcget "['claudeAiOauth']['t']")/$(python3 -c "import json;print(json.load(open('$T/cli.json')).get('keep'))")"; }
check() { [ "$(live)" = "$1" ] && echo "ok   $2" || fail "$2: got $(live), want $1"; }

login a; $CS save a >/dev/null
$CS add b >/dev/null;  check "-/-/1" "add logs out locally, keeps other config"
[ "$(kcget "['mcpOAuth']['m']")" = mcp-shared ] && echo "ok   add keeps connector logins" || fail "add dropped connector logins"
login b
$CS >/dev/null;        check "a/cli-a/1" "toggle back to a"
$CS >/dev/null;        check "b/cli-b/1" "toggle to b"
kcput "{\"claudeAiOauth\":{\"t\":\"cli-b\"},\"mcpOAuth\":{\"m\":\"slack-added-on-b\"}}"   # connect a connector while on b
$CS a >/dev/null;      check "a/cli-a/1" "switch by name"
[ "$(kcget "['mcpOAuth']['m']")" = slack-added-on-b ] && echo "ok   connector logins stay shared across a switch" || fail "connector logins were swapped"
[ "$($CS list | head -2 | tr -d ' ')" = "*>a
b" ] && echo "ok   list" || fail "list"

email() { python3 -c "import json;print(json.load(open('$T/cli.json'))['oauthAccount']['emailAddress'])"; }
$CS --cli b >/dev/null; check "a/cli-b/1" "--cli changes only the terminal login"
[ "$(email)" = "b@x" ] && echo "ok   --cli swaps the terminal account label" || fail "--cli label"
[ "$($CS list | head -2 | tr -d ' ')" = "*a
>b" ] && echo "ok   list shows app and terminal apart" || fail "split list"
$CS b >/dev/null;      check "b/cli-b/1" "full switch after --cli lines both up"
$CS a >/dev/null;      check "a/cli-a/1" "and back, nothing crossed over"
[ "$(email)" = "a@x" ] && echo "ok   terminal account label follows" || fail "label after switch"

# Usage: samples in the app's history file belong to whichever account was active when they were taken.
H=$T/app/plan-usage-history.json
sample() { python3 - "$H" "$1" "$2" "${3:-0}" <<'PY'
import json, os, sys, time
h, fh, sd, age = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), float(sys.argv[4])
d = json.load(open(h)) if os.path.exists(h) else {"version": 2, "samples": []}
d["samples"].append({"t": int(time.time() * 1000 - age * 3600e3), "org": "o", "u": {"fh": fh, "sd": sd}})
json.dump(d, open(h, "w"))
PY
}
u() { $CS usage --json | python3 -c "import json,sys;r={x['name']:x for x in json.load(sys.stdin)};print(r['$1']['five_hour'],r['$1']['week'])"; }
sample 99 99 1            # an hour ago, before a became active: must not count for a
[ "$(u a)" = "None None" ] && echo "ok   usage ignores samples from before the switch" || fail "usage pre-switch: $(u a)"
sample 50 60
[ "$(u a)" = "50 60" ] && echo "ok   usage reads the live account" || fail "usage live: $(u a)"
$CS b >/dev/null
[ "$(u a)" = "50 60" ] && [ "$(u b)" = "None None" ] && echo "ok   switching keeps the old account's usage" || fail "usage after switch: a=$(u a) b=$(u b)"
sample 95 20
[ "$(u b)" = "95 20" ] && [ "$(u a)" = "50 60" ] && echo "ok   new samples go to the new account only" || fail "attribution"
$CS usage --notify | grep -q "b is at 95%.*a 50%" && echo "ok   limit warning names the other account" || fail "notify"
[ -z "$($CS usage --notify)" ] && echo "ok   warning not repeated within the hour" || fail "notify repeated"
python3 - "$T/profiles/a/usage.json" <<'PY'
import json, sys, time
p = sys.argv[1]; s = json.load(open(p)); s["t"] = int(time.time() * 1000 - 6 * 3600e3); json.dump(s, open(p, "w"))
PY
[ "$(u a)" = "0 60" ] && echo "ok   5-hour usage shows 0 once its window has passed" || fail "rollover: $(u a)"
$CS a >/dev/null

# Live usage from a fake usage service: records each request's token, answers with $T/resp (status + body).
cat > "$T/srv.py" <<'PY'
import http.server, sys
T = sys.argv[1]
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        open(f"{T}/hits", "a").write(self.headers.get("Authorization", "") + "\n")
        code, body = open(f"{T}/resp").read().split("\n", 1)
        self.send_response(int(code)); self.end_headers(); self.wfile.write(body.encode())
    def log_message(self, *a): pass
s = http.server.HTTPServer(("127.0.0.1", 0), H); open(f"{T}/port", "w").write(str(s.server_port)); s.serve_forever()
PY
python3 "$T/srv.py" "$T" & SRV=$!; disown; trap 'kill $SRV 2>/dev/null; rm -rf "$T"; security delete-generic-password -s "$KC" -a "$USER" >/dev/null 2>&1 || true
  for a in a b c; do security delete-generic-password -s "$STORE" -a $a >/dev/null 2>&1 || true; done' EXIT
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$T/port" ] && break; sleep 0.2; done
export CLAUDE_SWITCH_USAGE_URL="http://127.0.0.1:$(cat "$T/port")/"
resets=$(python3 -c "import datetime as d;n=d.datetime.now(d.timezone.utc);print((n+d.timedelta(hours=2)).isoformat()+'|'+(n+d.timedelta(days=3)).isoformat())")
printf '200\n{"five_hour":{"utilization":17.4,"resets_at":"%s"},"seven_day":{"utilization":83.0,"resets_at":"%s"},"seven_day_opus":null}' "${resets%|*}" "${resets#*|}" > "$T/resp"
far=$(python3 -c "import time;print(int(time.time()*1000+8*3600e3))")
kcput "{\"claudeAiOauth\":{\"t\":\"cli-a\",\"accessToken\":\"tok-live\",\"expiresAt\":$far},\"mcpOAuth\":{\"m\":\"x\"}}"
hits() { wc -l < "$T/hits" 2>/dev/null | tr -d ' ' || echo 0; }
src() { $CS usage --json | python3 -c "import json,sys;r={x['name']:x for x in json.load(sys.stdin)};x=r['$1'];print(x['source'],x['five_resets'] is not None,x['week_resets'] is not None)"; }
[ "$(u a)" = "17 83" ] && [ "$(src a)" = "live True True" ] && echo "ok   live usage read with reset times" || fail "live: $(u a) $(src a)"
[ "$(head -1 "$T/hits")" = "Bearer tok-live" ] && echo "ok   asks with the terminal account's own token" || fail "auth header"
$CS usage >/dev/null; $CS usage --notify >/dev/null
[ "$(hits)" = 1 ] && echo "ok   asks at most once per 5 minutes" || fail "cache: $(hits) requests"
[ "$(u b)" = "95 20" ] && echo "ok   accounts without a token keep their app reading" || fail "b fallback: $(u b)"
python3 - "$T/profiles/a/live.json" <<'PY'
import json, sys; p = sys.argv[1]; c = json.load(open(p)); c["fetched"] -= 600e3; json.dump(c, open(p, "w"))
PY
printf '429\n{"error":"rate_limited"}' > "$T/resp"
[ "$(u a)" = "17 83" ] && [ "$(hits)" = 2 ] && echo "ok   rate-limited: keeps the last reading" || fail "429: $(u a) hits $(hits)"
u a >/dev/null; [ "$(hits)" = 2 ] && echo "ok   rate-limited: backs off instead of retrying" || fail "backoff: $(hits)"
python3 - "$T/profiles/a/live.json" <<'PY'
import json, sys, time; p = sys.argv[1]; c = json.load(open(p)); c["five_resets"] = time.time() - 60; json.dump(c, open(p, "w"))
PY
[ "$(u a)" = "0 83" ] && echo "ok   live 5-hour shows 0 after its reset time" || fail "live reset: $(u a)"
rm -f "$T/profiles/a/live.json"; past=$(python3 -c "import time;print(int(time.time()*1000-60e3))")
kcput "{\"claudeAiOauth\":{\"t\":\"cli-a\",\"accessToken\":\"tok-old\",\"expiresAt\":$past}}"
u a >/dev/null; [ "$(hits)" = 2 ] && echo "ok   expired token: no request, no refresh" || fail "expired token was used"
kcput "{\"claudeAiOauth\":{\"t\":\"cli-a\"},\"mcpOAuth\":{\"m\":\"x\"}}"

$CS share-chats >/dev/null
S=$T/app/claude-code-sessions
[ -L "$S/uuid-b" ] && [ -f "$S/uuid-b/org/chat-a.json" ] && [ -f "$S/uuid-a/org/chat-b.json" ] \
  && echo "ok   share-chats merges and links" || fail "share-chats"
$CS b >/dev/null; $CS share-chats >/dev/null
[ -d "$S/uuid-a" ] && [ ! -L "$S/uuid-a" ] && [ "$(ls "$S/uuid-a/org" | wc -l | tr -d ' ')" = 2 ] \
  && echo "ok   share-chats from the linked account makes no loop" || fail "share-chats loop"
echo "all passed"
