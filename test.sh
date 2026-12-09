#!/bin/bash
# Self-check against a fake Claude app folder and throwaway Keychain items. Never touches your real login.
set -euo pipefail
cd "$(dirname "$0")"
T=$(mktemp -d); trap 'rm -rf "$T"; for a in "$KC" ; do security delete-generic-password -s "$a" -a "$USER" >/dev/null 2>&1 || true; done
  for a in a b c; do security delete-generic-password -s "$STORE" -a $a >/dev/null 2>&1 || true; done' EXIT
export CLAUDE_SWITCH_DIR=$T/profiles CLAUDE_SWITCH_APP=$T/app CLAUDE_SWITCH_CLIJSON=$T/cli.json
export KC=cs-test-live-$$ STORE=cs-test-store-$$ CLAUDE_SWITCH_KC=cs-test-live-$$ CLAUDE_SWITCH_STORE=cs-test-store-$$
CS=./claude-switch; mkdir -p "$T/app/claude-code-sessions"

login() {  # simulate logging in to account $1 in the app and the CLI
  rm -f "$T/app/Cookies"; sqlite3 "$T/app/Cookies" "create table c(v); insert into c values('$1');"
  echo "{\"locale\":\"en\",\"oauth:tokenCache\":\"tok-$1\",\"lastKnownAccountUuid\":\"uuid-$1\"}" > "$T/app/config.json"
  echo "{\"keep\":1,\"oauthAccount\":{\"emailAddress\":\"$1@x\"}}" > "$T/cli.json"
  security add-generic-password -U -s "$KC" -a "$USER" -w "cli-$1"
  mkdir -p "$T/app/claude-code-sessions/uuid-$1/org"; echo "{}" > "$T/app/claude-code-sessions/uuid-$1/org/chat-$1.json"
}
live() { echo "$(sqlite3 "$T/app/Cookies" 'select v from c' 2>/dev/null || echo -)/$(security find-generic-password -s "$KC" -a "$USER" -w 2>/dev/null || echo -)/$(python3 -c "import json;print(json.load(open('$T/cli.json')).get('keep'))")"; }
check() { [ "$(live)" = "$1" ] && echo "ok   $2" || { echo "FAIL $2: got $(live), want $1"; exit 1; }; }

login a; $CS save a >/dev/null
$CS add b >/dev/null;  check "-/-/1" "add logs out locally, keeps other config"
login b
$CS >/dev/null;        check "a/cli-a/1" "toggle back to a"
$CS >/dev/null;        check "b/cli-b/1" "toggle to b"
$CS a >/dev/null;      check "a/cli-a/1" "switch by name"
[ "$($CS list | head -2 | tr -d ' ')" = "*>a
b" ] && echo "ok   list" || { echo "FAIL list"; exit 1; }

email() { python3 -c "import json;print(json.load(open('$T/cli.json'))['oauthAccount']['emailAddress'])"; }
$CS --cli b >/dev/null; check "a/cli-b/1" "--cli changes only the terminal login"
[ "$(email)" = "b@x" ] && echo "ok   --cli swaps the terminal account label" || { echo "FAIL --cli label"; exit 1; }
[ "$($CS list | head -2 | tr -d ' ')" = "*a
>b" ] && echo "ok   list shows app and terminal apart" || { echo "FAIL split list"; exit 1; }
$CS b >/dev/null;      check "b/cli-b/1" "full switch after --cli lines both up"
$CS a >/dev/null;      check "a/cli-a/1" "and back, nothing crossed over"
[ "$(email)" = "a@x" ] && echo "ok   terminal account label follows" || { echo "FAIL label after switch"; exit 1; }

$CS share-chats >/dev/null
S=$T/app/claude-code-sessions
[ -L "$S/uuid-b" ] && [ -f "$S/uuid-b/org/chat-a.json" ] && [ -f "$S/uuid-a/org/chat-b.json" ] \
  && echo "ok   share-chats merges and links" || { echo "FAIL share-chats"; exit 1; }
$CS b >/dev/null; $CS share-chats >/dev/null
[ -d "$S/uuid-a" ] && [ ! -L "$S/uuid-a" ] && [ "$(ls "$S/uuid-a/org" | wc -l | tr -d ' ')" = 2 ] \
  && echo "ok   share-chats from the linked account makes no loop" || { echo "FAIL share-chats loop"; exit 1; }
echo "all passed"
