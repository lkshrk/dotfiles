#!/usr/bin/env bash
# shellcheck disable=SC2016
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
home="$("$repo/scripts/render-home.sh" towerr "$tmp/render")"
export ENV_DIR="$home/.config/env" XDG_RUNTIME_DIR="$tmp/run" XDG_CONFIG_HOME="$tmp/config" FAKE_VAULT="$tmp/state" DISPLAY=:0 VAULT_BACKEND=bw
unset VAULT_ACCOUNT AGENT_VAULT_STATE BITWARDENCLI_APPDATA_DIR
mkdir -p "$tmp/bin" "$XDG_RUNTIME_DIR" "$FAKE_VAULT" "$ENV_DIR/secrets"
env_cmd="$ENV_DIR/bin/vault-env"
get_cmd="$ENV_DIR/bin/vault-get"
set_cmd="$ENV_DIR/bin/vault-set"

cat > "$FAKE_VAULT/items.json" <<'EOF'
[
  {"name": "local-agents", "folderId": "f1", "login": {"username": null, "password": "gw-key"}, "notes": null},
  {"name": "local-agents", "folderId": null, "login": {"username": null, "password": "wrong-folder"}, "notes": null},
  {"name": "gh-cli", "folderId": null, "login": {"username": "me", "password": "gh-token"}, "notes": null},
  {"name": "root-CA", "folderId": null, "login": {"username": "CERTDATA", "password": null}, "notes": null},
  {"name": "note-only", "folderId": null, "login": null, "notes": "note-secret"},
  {"name": "dup", "folderId": null, "login": {"password": "a"}, "notes": null},
  {"name": "dup", "folderId": null, "login": {"password": "b"}, "notes": null}
]
EOF
printf '%s\n' '[{"id": "f1", "name": "ENV"}, {"id": null, "name": "No Folder"}]' > "$FAKE_VAULT/folders.json"

cat > "$tmp/bin/bw" <<'EOF'
#!/bin/sh
interactive=true
[ "$1" = --nointeraction ] && { interactive=false; shift; }
case $1 in
  list | sync)
    mkdir "$FAKE_VAULT/running" 2>/dev/null || echo x >> "$FAKE_VAULT/overlaps"
    trap 'rmdir "$FAKE_VAULT/running" 2>/dev/null' EXIT
    sleep 0.2 ;;
esac
case $1 in
  unlock)
    echo x >> "$FAKE_VAULT/prompts"
    printf '%s' "$(cat "$FAKE_VAULT/next-key" 2>/dev/null || echo good-key)"
    rm -f "$FAKE_VAULT/next-key"
    exec sleep 30 ;;
  list)
    # Real bw asks for the master password on a locked vault unless told not to.
    [ "$interactive" = true ] && { echo x >> "$FAKE_VAULT/interactive"; exit 1; }
    [ "${BW_SESSION:-}" = good-key ] && [ -n "${BITWARDEN_DESKTOP_PROXY_PATH:-}" ] || exit 1
    echo x >> "$FAKE_VAULT/lists"
    cat "$FAKE_VAULT/$2.json" ;;
  sync) : > "$FAKE_VAULT/synced" ;;
  encode) exit 1 ;;
  create | edit)
    [ "$interactive" = false ] && [ "${BW_SESSION:-}" = good-key ] && [ ! -e "$FAKE_VAULT/read-only" ] || exit 1
    base64 -d > "$FAKE_VAULT/new.json"
    if [ "$1" = create ]; then
      jq --slurpfile new "$FAKE_VAULT/new.json" '. + [$new[0] + {id: "created"}]' "$FAKE_VAULT/items.json"
    else
      jq --slurpfile new "$FAKE_VAULT/new.json" --arg id "$3" 'map(if .id == $id then $new[0] else . end)' "$FAKE_VAULT/items.json"
    fi > "$FAKE_VAULT/items.next" && mv "$FAKE_VAULT/items.next" "$FAKE_VAULT/items.json"
    cat "$FAKE_VAULT/new.json" ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$tmp/bin/bw"
export PATH="$tmp/bin:$PATH"

unset LITELLM_API LITELLM_API_KEY GITHUB_TOKEN NOTE A B MISSING DUP BW_SESSION VAULT_ENV_STRICT
fail() { printf 'vault-env: %s\n' "$1" >&2; exit 1; }
count() { [ -e "$FAKE_VAULT/$1" ] && wc -l < "$FAKE_VAULT/$1" | tr -d ' ' || echo 0; }
reset() { rm -rf "$XDG_RUNTIME_DIR/vault" "$FAKE_VAULT/prompts" "$FAKE_VAULT/lists" "$FAKE_VAULT/next-key" "$FAKE_VAULT/synced"; }

printf '%s\n' '# comment' 'ENV/local-agents LITELLM_API' 'gh-cli GITHUB_TOKEN' 'note-only NOTE' > "$ENV_DIR/secrets/test.envmap"
printf '%s\n' 'missing-item MISSING' 'gh-cli GITHUB_TOKEN' > "$ENV_DIR/secrets/missing.envmap"
printf '%s\n' 'dup DUP' > "$ENV_DIR/secrets/dup.envmap"

reset
out=$("$env_cmd" test -- sh -c 'printf "%s|%s|%s|%s" "$LITELLM_API" "$GITHUB_TOKEN" "$NOTE" "${BW_SESSION:-unset}"' </dev/null 2>/dev/null) ||
  fail 'profile run failed'
[ "$out" = 'gw-key|gh-token|note-secret|unset' ] || fail "profile injected '$out'"
[ "$(count lists)" = 2 ] || fail "one run listed $(count lists) times instead of items and folders once"
[ "$(count prompts)" = 1 ] || fail 'profile run did not unlock exactly once'

out=$(GITHUB_TOKEN=keep "$env_cmd" test -- sh -c 'printf %s "$GITHUB_TOKEN"' </dev/null 2>/dev/null)
[ "$out" = keep ] || fail 'an already-set variable was overwritten'
[ "$(count prompts)" = 1 ] || fail 'an unlocked vault prompted again'

"$get_cmd" gh-cli >/dev/null 2>&1 </dev/null & "$get_cmd" note-only >/dev/null 2>&1 </dev/null & "$env_cmd" test -- true </dev/null >/dev/null 2>&1 &
wait
[ "$(count overlaps)" = 0 ] || fail "bw ran $(count overlaps) times alongside another bw on the same data.json"

out=$("$env_cmd" missing -- true </dev/null 2>&1) && fail 'strict mode ran with a missing secret'
case $out in *'could not retrieve missing-item for MISSING'*) ;; *) fail "missing secret gave no reason: $out" ;; esac
out=$(VAULT_ENV_STRICT=0 "$env_cmd" missing -- sh -c 'printf %s "$GITHUB_TOKEN"' </dev/null 2>/dev/null) ||
  fail 'non-strict mode refused to run'
[ "$out" = gh-token ] || fail 'non-strict mode lost the secrets it found'

"$env_cmd" dup -- true </dev/null 2>/dev/null && fail 'an ambiguous item name was accepted'

out=$("$env_cmd" --pairs gh-cli A ENV/local-agents B -- sh -c 'printf "%s|%s" "$A" "$B"' </dev/null 2>/dev/null)
[ "$out" = 'gh-token|gw-key' ] || fail "--pairs injected '$out'"

reset; printf 'stale-key' > "$FAKE_VAULT/next-key"
out=$("$env_cmd" --pairs gh-cli A -- sh -c 'printf %s "$A"' </dev/null 2>/dev/null) || fail 'a rejected session was not replaced'
[ "$out" = gh-token ] || fail 'retry after a rejected session injected the wrong value'
[ "$(count prompts)" = 2 ] || fail 'a rejected session did not unlock again exactly once'
[ "$(count interactive)" = 0 ] || fail 'bw list ran without --nointeraction and would hang on a password prompt'

reset
[ "$("$get_cmd" gh-cli </dev/null)" = gh-token ] || fail 'vault-get password'
[ "$("$get_cmd" --field username root-CA </dev/null)" = CERTDATA ] || fail 'vault-get --field username'
[ "$("$get_cmd" ENV/local-agents </dev/null)" = gw-key ] || fail 'vault-get folder/item'
"$get_cmd" dup </dev/null >/dev/null && fail 'vault-get accepted an ambiguous name'
"$get_cmd" --field bogus gh-cli </dev/null 2>/dev/null && fail 'vault-get accepted an unknown field'
for _ in $(seq 50); do [ -e "$FAKE_VAULT/synced" ] && break; sleep 0.1; done
[ -e "$FAKE_VAULT/synced" ] || fail 'unlock did not sync'

jq '. + [{"id": "org", "type": 1, "name": "shared", "organizationId": "o1", "login": {"password": "x"}},
  {"id": "note", "type": 2, "name": "typed-note", "organizationId": null, "notes": "x"}]' "$FAKE_VAULT/items.json" > "$tmp/items" &&
  mv "$tmp/items" "$FAKE_VAULT/items.json"
out=$(printf first | "$set_cmd" fresh 2>&1) || fail "vault-set could not create: $out"
case $out in *first*) fail 'vault-set printed the value' ;; esac
[ "$("$get_cmd" fresh </dev/null)" = first ] || fail 'vault-set created the wrong value'
printf second | "$set_cmd" fresh 2>/dev/null || fail 'vault-set could not update'
[ "$("$get_cmd" fresh </dev/null)" = second ] || fail 'vault-set did not update the item in place'
before=$(cat "$FAKE_VAULT/items.json")
for name in dup shared typed-note agents/fresh; do
  printf new | "$set_cmd" "$name" 2>/dev/null && fail "vault-set wrote to $name"
done
printf '' | "$set_cmd" fresh 2>/dev/null && fail 'vault-set stored an empty value'
printf new | VAULT_ACCOUNT=agent "$set_cmd" fresh 2>/dev/null && fail 'vault-set ran on the agents account'
printf new | VAULT_BACKEND=rbw "$set_cmd" fresh 2>/dev/null && fail 'vault-set ran on rbw'
: > "$FAKE_VAULT/read-only"
printf new | "$set_cmd" fresh 2>/dev/null && fail 'vault-set hid a failed write'
[ "$(cat "$FAKE_VAULT/items.json")" = "$before" ] || fail 'a refused vault-set changed the vault'

printf '%s\n' 'vault-env: profiles, --pairs, strict mode, ambiguity, session retry, vault-get and vault-set passed'
