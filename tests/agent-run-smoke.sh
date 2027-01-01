#!/bin/sh
set -eu

repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
unset ANTHROPIC_BASE_URL ANTHROPIC_AUTH_TOKEN ANTHROPIC_API_KEY CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY \
  LITELLM_API LITELLM_API_KEY LITELLM_BASE_URL GITHUB_PERSONAL_ACCESS_TOKEN HF_TOKEN NODE_EXTRA_CA_CERTS \
  LAN_CA_PATH GH_TOKEN GHCR_TOKEN CLAUDE_BIN CODEX_BIN OPENCODE_BIN
tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT HUP INT TERM
ENV_PACKAGE_DIR="$("$repo/scripts/render-home.sh" towerr "$tmpdir/render")/.config/env"
mkdir -p "$tmpdir/env/bin" "$tmpdir/bin" "$tmpdir/rbw" "$tmpdir/shim" "$tmpdir/sys"
# A PATH without a real bw or rbw, so no test can read the vault.
for tool in sh sed readlink tr cat uname dirname env mkdir id find grep base64 cp mv rm date mktemp sleep ln; do
  ln -s "$(command -v "$tool")" "$tmpdir/sys/$tool"
done
env_dir=$tmpdir/env

ln -s "$ENV_PACKAGE_DIR/bin/agent-run" "$env_dir/bin/agent-run"
ln -s "$ENV_PACKAGE_DIR/bin/agent-sandbox" "$env_dir/bin/agent-sandbox"
ln -s "$ENV_PACKAGE_DIR/bin/agent-sandbox-open" "$env_dir/bin/agent-sandbox-open"
ln -s "$ENV_PACKAGE_DIR/bin/vault-env" "$env_dir/bin/vault-env"
ln -s "$ENV_PACKAGE_DIR/bin/vault-unlock" "$env_dir/bin/vault-unlock"
ln -s "$ENV_PACKAGE_DIR/lib" "$env_dir/lib"
ln -s "$ENV_PACKAGE_DIR/secrets" "$env_dir/secrets"
ln -s "$ENV_PACKAGE_DIR/sandbox" "$env_dir/sandbox"
printf '#!/bin/sh\nprintf "%%s\\n" token-file\n' > "$env_dir/bin/local-agents-token"
cat > "$tmpdir/rbw/rbw" <<'EOF'
#!/bin/sh
case $1 in
  unlocked) exit 0 ;;
  get) for a; do :; done; printf 'secret-%s\n' "$a" ;;
  *) exit 1 ;;
esac
EOF
cat > "$tmpdir/bin/agent" <<'EOF'
#!/bin/sh
printf '%s\n' "name=${0##*/}" "base=${ANTHROPIC_BASE_URL:-}" "token=${ANTHROPIC_AUTH_TOKEN:-}" \
  "discovery=${CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY:-}" "litellm=${LITELLM_API:-}" \
  "litellm_key=${LITELLM_API_KEY:-}" "github=${GITHUB_PERSONAL_ACCESS_TOKEN:-}" "hf=${HF_TOKEN:-}" \
  "gh_token=${GH_TOKEN:-}" "ghcr=${GHCR_TOKEN:-}" "ca=${NODE_EXTRA_CA_CERTS:-}" "custom=${ANTHROPIC_CUSTOM_MODEL_OPTION:-}" "args=$*"
EOF
chmod +x "$env_dir/bin/local-agents-token" "$tmpdir/rbw/rbw" "$tmpdir/bin/agent"
for name in claude codex opencode; do
  ln -s agent "$tmpdir/bin/$name"
done
ln -s "$env_dir/bin/agent-run" "$tmpdir/shim/opencode"
mkdir "$tmpdir/rel"
ln -s ../env/bin/agent-run "$tmpdir/rel/opencode"

ENV_DIR=$env_dir
LAN_CA_PATH=/nonexistent
AGENT_SANDBOX_PROFILES=$tmpdir/no-profiles
export ENV_DIR LAN_CA_PATH AGENT_SANDBOX_PROFILES
unset AGENT_SANDBOX
with_rbw="$tmpdir/shim:$tmpdir/rbw:$tmpdir/bin:$tmpdir/sys"
without_rbw="$tmpdir/shim:$tmpdir/bin:$tmpdir/sys"
# shellcheck source=../home/dot_config/env/functions/agents
. "$ENV_PACKAGE_DIR/functions/agents"

fail() {
  printf 'agent-run: %s\n' "$1" >&2
  exit 1
}
field() { printf '%s\n' "$1" | sed -n "s/^$2=//p"; }
expect() {
  [ "$(field "$1" "$2")" = "$3" ] || fail "$4: unexpected $2"
}

# shellcheck disable=SC2016
printf '#!/bin/sh\nprintf "%%s\\n" "$TMPDIR"\n: >"$TMPDIR/left"\n: >"$TMPDIR/node-compile-cache/entry"\n' >"$tmpdir/scratch-client"
chmod +x "$tmpdir/scratch-client"
echo 1 >"$tmpdir/procs"
scratch=$(PATH=$without_rbw HOME=$tmpdir/home XDG_CACHE_HOME=$tmpdir/cache AGENT_SANDBOX=0 AGENT_OOM_GUARD=1 \
  AGENT_SCOPE_PROCS=$tmpdir/procs CLAUDE_BIN=$tmpdir/scratch-client "$env_dir/bin/agent-run" --launch claude 2>/dev/null)
case $scratch in
  "$tmpdir/cache/agent/s."*) ;;
  *) fail "a session got no scratch folder of its own: $scratch" ;;
esac
sleep 7
[ -f "$scratch/left" ] || fail 'the scratch folder was deleted while a process of the session was running'
: >"$tmpdir/procs"
for _ in 1 2 3 4 5 6 7 8; do [ -d "$scratch" ] || break; sleep 1; done
[ ! -e "$scratch" ] || fail 'the scratch folder outlived its session'
[ -f "$tmpdir/cache/agent/node-compile-cache/entry" ] || fail 'the shared Node cache was lost with the session'

shortcut_test=$(PATH=$with_rbw ENV_DIR=$ENV_PACKAGE_DIR sh -ic '
  . "$ENV_DIR/functions/agents"
  agent_run() { printf "%s:%s:%s\n" "${AGENT_SANDBOX:-unset}" "$1" "$2"; }
  claude prompt; codex prompt; cc prompt; cx prompt; oc prompt; cc-sb prompt; cx-sb prompt; oc-sb prompt
  exit 0
' 2>/dev/null)
[ "$shortcut_test" = "0:claude:prompt
0:codex:prompt
0:claude:prompt
0:codex:prompt
0:opencode:prompt
1:claude:prompt
1:codex:prompt
1:opencode:prompt" ] || fail 'native and sandbox shortcuts must select the requested isolation'

out=$(PATH=$with_rbw claude --model m 'two words')
expect "$out" name claude claude
expect "$out" base https://api.ai.h-cloud.lan claude
expect "$out" token secret-local-agents claude
expect "$out" discovery 1 claude
expect "$out" github secret-gh-cli claude
expect "$out" litellm_key secret-local-agents claude
expect "$out" args '--model m two words' claude
[ -z "${ANTHROPIC_BASE_URL:-}${ANTHROPIC_AUTH_TOKEN:-}" ] || fail 'claude leaked into the caller'
out=$(PATH=$with_rbw LITELLM_BASE_URL=https://gateway.example claude)
expect "$out" base https://gateway.example 'claude base override'

out=$(PATH=$with_rbw ANTHROPIC_AUTH_TOKEN=leak LITELLM_API=leak claude_hass)
expect "$out" token secret-hass-agent claude-hass
expect "$out" litellm secret-hass-agent claude-hass

out=$(PATH=$with_rbw ANTHROPIC_BASE_URL=https://leak.example ANTHROPIC_AUTH_TOKEN=leak \
  ANTHROPIC_CUSTOM_MODEL_OPTION=leak ccs prompt)
expect "$out" base '' claude-sub
expect "$out" token '' claude-sub
expect "$out" custom '' claude-sub
expect "$out" litellm secret-local-agents claude-sub
expect "$out" args prompt claude-sub
out=$(PATH=$with_rbw ANTHROPIC_BASE_URL=https://leak.example claude_sub)
expect "$out" base '' 'claude_sub name'
out=$(PATH=$with_rbw cc-hass)
expect "$out" token secret-hass-agent 'cc-hass alias'
out=$(PATH=$with_rbw "$env_dir/bin/agent-run" claude-hass x)
expect "$out" args x 'agent-run claude-hass'

out=$(PATH=$with_rbw codex exec x)
expect "$out" name codex codex
expect "$out" litellm secret-local-agents codex
expect "$out" github secret-gh-cli codex
expect "$out" hf '' codex

out=$(PATH=$with_rbw opencode run 'a b')
expect "$out" name opencode opencode
expect "$out" litellm_key secret-local-agents opencode
expect "$out" github secret-gh-cli opencode
expect "$out" args 'run a b' opencode
out=$(PATH=$with_rbw oc --version)
expect "$out" name opencode oc
expect "$out" litellm_key secret-local-agents oc

out=$(PATH=$without_rbw opencode)
expect "$out" litellm_key token-file 'opencode without rbw'
expect "$out" github '' 'opencode without rbw'
out=$(PATH=$without_rbw claude)
expect "$out" token token-file 'claude without rbw'
if PATH=$without_rbw claude_hass >/dev/null 2>&1; then fail 'claude-hass fell back to the local-agents token'; fi
out=$(PATH="$tmpdir/rel:$without_rbw" opencode)
expect "$out" name opencode 'relative symlink resolves past agent-run'
dispatchers=$tmpdir/state/omarchy/agent-accounts/bin
mkdir -p "$dispatchers"
for name in claude codex; do
  printf '#!/bin/sh\nprintf "%%s\\n" name=dispatcher\n' > "$dispatchers/$name"
  chmod +x "$dispatchers/$name"
  out=$(PATH="$dispatchers:$with_rbw" "$name")
  expect "$out" name "$name" "$name past the Omarchy dispatcher"
done
for bad in nope ''; do
  set +e
  PATH=$with_rbw "$env_dir/bin/agent-run" $bad >/dev/null 2>&1
  status=$?
  set -e
  [ "$status" = 2 ] || fail "agent-run '$bad' exited $status, want 2"
done

printf '#!/bin/sh\nexit 1\n' > "$env_dir/bin/local-agents-token"
if PATH=$without_rbw opencode >/dev/null 2>&1; then fail 'opencode launched without a gateway key'; fi
out=$(PATH=$without_rbw codex)
expect "$out" litellm '' 'codex without any key'

: > "$tmpdir/ca.pem"
out=$(PATH=$with_rbw LAN_CA_PATH="$tmpdir/ca.pem" codex)
expect "$out" ca "$tmpdir/ca.pem" 'LAN CA'
out=$(PATH=$with_rbw NODE_EXTRA_CA_CERTS=/inherited.pem LAN_CA_PATH="$tmpdir/ca.pem" codex)
expect "$out" ca /inherited.pem 'inherited CA'

mkdir -p "$tmpdir/bwrap" "$tmpdir/profiles" "$tmpdir/home/proj/w" "$tmpdir/home/.config" "$tmpdir/home/Dev/x" "$tmpdir/home/.local/share/mise/shims"
echo owner > "$tmpdir/home/.local/share/mise/shims/tool"
sbx_home=$tmpdir/home
sbx_state=$sbx_home/.local/state/agent-sandbox
write_profile() {
  printf '%s\n' '# comment' 'rw ~/proj' 'ro ~/.config/env' 'ro %r/agent-vault' 'private ~/.cache' \
    'copy ~/.local/share/mise' 'setenv FOO bar baz' 'unsetenv EXTRA' "$@" > "$tmpdir/profiles/claude.paths"
}
write_profile
cat > "$tmpdir/bwrap/bwrap" <<'EOF'
#!/bin/sh
printf 'bwrap=%s\n' "$*"
while [ "$#" -gt 0 ]; do
  a=$1
  shift
  [ "$a" = -- ] && break
done
exec "$@"
EOF
chmod +x "$tmpdir/bwrap/bwrap"
with_bwrap="$tmpdir/bwrap:$with_rbw"
sandboxed_in() {
  dir=$1
  shift
  (cd "$dir" && HOME="$sbx_home" XDG_STATE_HOME="$sbx_home/.local/state" AGENT_SANDBOX_PROFILES="$tmpdir/profiles" XDG_RUNTIME_DIR="$tmpdir/rt" "$@")
}
sandboxed() { sandboxed_in "$sbx_home/proj/w" "$@"; }
has() {
  want=${2# }
  case " $(field "$1" bwrap) " in
    *" ${want% } "*) ;;
    *) fail "$3: bwrap arguments lack '$want'" ;;
  esac
}
before() {
  args=" $(field "$1" bwrap) "
  rest=${args#*" $2 "}
  [ "$rest" != "$args" ] || fail "$4: bwrap arguments lack '$2'"
  case $rest in
    *" $3 "*) ;;
    *) fail "$4: '$3' does not follow '$2'" ;;
  esac
}
refused() {
  want=$1
  label=$2
  shift 2
  set +e
  out=$("$@" 2>"$tmpdir/err")
  status=$?
  set -e
  [ "$status" = 1 ] || fail "$label exited $status, want 1"
  [ -z "$out" ] || fail "$label: the client ran"
  grep -qF -- "$want" "$tmpdir/err" || fail "$label: no '$want' message"
}

out=$(PATH=$with_bwrap sandboxed cc_sb --model m)
label='claude in the sandbox'
has "$out" "--tmpfs /tmp --bind /tmp/agent /tmp/agent --tmpfs $sbx_home " "$label"
has "$out" "--ro-bind-try $env_dir/bin/agent-sandbox-open /usr/bin/xdg-open --setenv BROWSER /usr/bin/xdg-open " "$label"
has "$out" "--bind-try $sbx_home/proj $sbx_home/proj " "$label"
has "$out" "--ro-bind-try $sbx_home/.config/env $sbx_home/.config/env " "$label"
has "$out" "--ro-bind-try $tmpdir/rt/agent-vault $tmpdir/rt/agent-vault " "$label"
has "$out" "--bind $sbx_state/private/.cache $sbx_home/.cache " "$label"
has "$out" "--bind $sbx_state/private/.local_share_mise $sbx_home/.local/share/mise " "$label"
has "$out" '--setenv FOO bar baz ' "$label"
has "$out" '--unsetenv EXTRA ' "$label"
for var in BW_SESSION SSH_AUTH_SOCK DISPLAY XAUTHORITY WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS; do
  has "$out" "--unsetenv $var " "$label"
done
has "$out" '--unshare-pid ' "$label"
before "$out" "--tmpfs $sbx_home" "--bind-try $sbx_home/proj $sbx_home/proj" "$label"
before "$out" "--bind $sbx_state/private/.cache $sbx_home/.cache" "--remount-ro $sbx_home" "$label"
has "$out" " --remount-ro $sbx_home --chdir $sbx_home/proj/w -- $tmpdir/bin/claude --model m" "$label"
case $(field "$out" bwrap) in
  *"--bind $sbx_home/proj/w "*) fail 'the work directory got its own bind' ;;
esac
[ -d "$sbx_state/private/.cache" ] || fail 'the private directory was not created'
[ "$(cat "$sbx_state/private/.local_share_mise/shims/tool")" = owner ] || fail 'the copy was not seeded from the owner directory'
echo agent > "$sbx_state/private/.local_share_mise/shims/tool"
echo newer > "$sbx_home/.local/share/mise/shims/tool"
PATH=$with_bwrap sandboxed cc_sb >/dev/null
[ "$(cat "$sbx_state/private/.local_share_mise/shims/tool")" = agent ] || fail 'a later launch overwrote the agent copy'
expect "$out" args '--model m' "$label"
expect "$out" gh_token secret-gh-cli "$label"
login=$sbx_state/private/.cache/agent-sandbox
want=$(printf '%s' 'agent:secret-ghcr-read-packages' | base64 | tr -d '\n')
for file in "$login/helm-registry.json" "$login/docker/config.json"; do
  grep -qF "\"ghcr.io\":{\"auth\":\"$want\"}" "$file" || fail "$file lacks the ghcr login"
done
expect "$out" ghcr '' "$label"
out=$(PATH=$with_bwrap GH_TOKEN=mine sandboxed cc_sb)
expect "$out" gh_token secret-gh-cli 'the owner GH_TOKEN stays outside the sandbox'
out=$(PATH=$with_rbw claude)
expect "$out" gh_token secret-gh-cli 'claude outside the sandbox'
out=$(PATH=$with_bwrap sandboxed claude_hass x)
has "$out" " -- $tmpdir/bin/claude x" 'claude-hass in the sandbox'
out=$(PATH=$with_bwrap sandboxed cx_sb exec x)
expect "$out" bwrap '' 'codex without a profile'
expect "$out" name codex 'codex without a profile'
expect "$out" args 'exec x' 'codex without a profile'

out=$(PATH=$with_bwrap sandboxed_in "$sbx_home/Dev/x" env -u AGENT_SANDBOX_PROFILES "$env_dir/bin/agent-run" claude)
has "$out" "--bind-try $sbx_home/Dev $sbx_home/Dev " 'the shipped claude.paths'
has "$out" "--bind $sbx_state/private/.cache $sbx_home/.cache " 'the shipped claude.paths'
out=$(PATH=$with_bwrap sandboxed_in "$sbx_home/Dev/x" env -u AGENT_SANDBOX_PROFILES "$env_dir/bin/agent-run" codex)
before "$out" "--bind-try $sbx_home/.codex $sbx_home/.codex" "--bind $sbx_state/private/.codex_ipc $sbx_home/.codex/ipc" 'the shipped codex.paths'
has "$out" "--bind $sbx_state/private/.codex_app-server-daemon $sbx_home/.codex/app-server-daemon" 'the shipped codex.paths'
out=$(PATH=$with_bwrap sandboxed_in "$sbx_home/Dev/x" env -u AGENT_SANDBOX_PROFILES "$env_dir/bin/agent-run" codex exec x)
has "$out" " -- $tmpdir/bin/codex --sandbox danger-full-access exec x" 'codex leaves sandboxing to agent-sandbox'
out=$(PATH=$with_bwrap sandboxed_in "$sbx_home/Dev/x" env -u AGENT_SANDBOX_PROFILES "$env_dir/bin/agent-run" opencode)
has "$out" "--bind $sbx_state/private/.local_state_opencode $sbx_home/.local/state/opencode" 'the shipped opencode.paths'
has "$out" "--ro-bind-try $sbx_home/.config/opencode $sbx_home/.config/opencode" 'the shipped opencode.paths'

out=$(PATH=$with_bwrap AGENT_SANDBOX=0 sandboxed claude 2>"$tmpdir/err")
expect "$out" bwrap '' 'AGENT_SANDBOX=0'
expect "$out" name claude 'AGENT_SANDBOX=0'
grep -q 'agent-run: sandbox disabled' "$tmpdir/err" || fail 'AGENT_SANDBOX=0 gave no warning'

refused 'agent-run: bwrap not found' 'claude without bwrap' env PATH="$with_rbw" sh -c "cd '$sbx_home/proj/w' && HOME='$sbx_home' AGENT_SANDBOX_PROFILES='$tmpdir/profiles' '$env_dir/bin/agent-run' claude"
mkdir -p "$tmpdir/darwin"; printf '#!/bin/sh\necho Darwin\n' > "$tmpdir/darwin/uname"; chmod +x "$tmpdir/darwin/uname"
out=$(PATH="$tmpdir/darwin:$with_rbw" sandboxed cc_sb 2>"$tmpdir/err")
expect "$out" name claude 'macOS without bwrap'
[ ! -s "$tmpdir/err" ] || fail 'macOS without bwrap printed a warning'
run_sbx() { sandboxed_in "$1" env PATH="$with_bwrap" "$env_dir/bin/agent-run" claude; }
refused "agent-sandbox: $sbx_home is not under a read-write path" 'the home directory as the work directory' run_sbx "$sbx_home"
refused "agent-sandbox: $sbx_home/.config is not under a read-write path" 'an unlisted work directory' run_sbx "$sbx_home/.config"
refused 'agent-run: the sandbox needs the agent vault account' 'a personal vault account' sandboxed env PATH="$with_bwrap" VAULT_ACCOUNT=personal "$env_dir/bin/agent-run" claude
write_profile 'exec ~/x'
refused "agent-sandbox: $tmpdir/profiles/claude.paths: unknown line: exec ~/x" 'a bad profile line' run_sbx "$sbx_home/proj/w"
write_profile 'setenv ONLYNAME'
refused "agent-sandbox: $tmpdir/profiles/claude.paths: unknown line: setenv ONLYNAME" 'setenv without a value' run_sbx "$sbx_home/proj/w"
printf 'rw ~/proj \r\nunsetenv EXTRA\r\n' > "$tmpdir/profiles/claude.paths"
out=$(PATH=$with_bwrap sandboxed cc_sb)
has "$out" "--bind-try $sbx_home/proj $sbx_home/proj " 'a profile with CRLF and trailing blanks'
has "$out" '--unsetenv EXTRA ' 'a profile with CRLF and trailing blanks'
write_profile

mkdir -p "$sbx_home/extra/w"
printf '%s\n' 'rw ~/extra' 'setenv LOCAL yes' > "$tmpdir/profiles/claude.local.paths"
out=$(PATH=$with_bwrap sandboxed cc_sb)
before "$out" "--bind-try $sbx_home/proj $sbx_home/proj" "--bind-try $sbx_home/extra $sbx_home/extra" 'a local list'
has "$out" '--setenv LOCAL yes ' 'a local list'
out=$(PATH=$with_bwrap sandboxed_in "$sbx_home/extra/w" cc_sb)
has "$out" " --chdir $sbx_home/extra/w -- " 'a work directory under a local list path'
echo 'exec ~/x' > "$tmpdir/profiles/claude.local.paths"
refused "agent-sandbox: $tmpdir/profiles/claude.local.paths: unknown line: exec ~/x" 'a bad local list line' run_sbx "$sbx_home/proj/w"
rm "$tmpdir/profiles/claude.local.paths"
refused "agent-sandbox: $sbx_home/extra/w is not under a read-write path" 'a removed local list' run_sbx "$sbx_home/extra/w"

wl=$tmpdir/rt/wayland-7
wl_args="--ro-bind $wl $wl --setenv WAYLAND_DISPLAY wayland-7"
mkdir -p "$tmpdir/rt"
python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$wl"
out=$(PATH=$with_bwrap WAYLAND_DISPLAY=wayland-7 sandboxed cc_sb)
case $(field "$out" bwrap) in
  *wayland-7*) fail 'a profile without a wayland line got the Wayland socket' ;;
esac
write_profile wayland
out=$(PATH=$with_bwrap WAYLAND_DISPLAY=wayland-7 sandboxed cc_sb)
before "$out" '--unsetenv WAYLAND_DISPLAY' "$wl_args" 'a wayland line'
out=$(unset WAYLAND_DISPLAY; PATH=$with_bwrap sandboxed cc_sb)
has "$out" "$wl_args" 'a wayland line without WAYLAND_DISPLAY'
out=$(PATH=$with_bwrap WAYLAND_DISPLAY=wayland-7 sandboxed_in "$sbx_home/Dev/x" env -u AGENT_SANDBOX_PROFILES "$env_dir/bin/agent-run" claude)
has "$out" "$wl_args" 'the shipped claude.paths'
for name in codex opencode; do
  out=$(PATH=$with_bwrap WAYLAND_DISPLAY=wayland-7 sandboxed_in "$sbx_home/Dev/x" env -u AGENT_SANDBOX_PROFILES "$env_dir/bin/agent-run" "$name")
  case $(field "$out" bwrap) in
    *wayland-7*) fail "the shipped $name.paths passes the Wayland socket" ;;
  esac
done
rm "$wl"
out=$(PATH=$with_bwrap WAYLAND_DISPLAY=wayland-7 sandboxed cc_sb)
case $(field "$out" bwrap) in
  *'--setenv WAYLAND_DISPLAY'*) fail 'a wayland line without a socket set WAYLAND_DISPLAY' ;;
esac
write_profile

out=$(PATH=$with_rbw OPENCODE_BIN="$tmpdir/bin/codex" opencode)
expect "$out" name codex 'OPENCODE_BIN override'
rm "$tmpdir/bin/opencode"
set +e
PATH=$with_rbw opencode >/dev/null 2>&1
status=$?
set -e
[ "$status" = 127 ] || fail "missing opencode binary exited $status, want 127"

if [ "$(uname -s)" = Linux ]; then
  mkdir -p "$tmpdir/killed/bin"
  printf '#!/bin/sh\nstty raw\nkill -9 $$\n' >"$tmpdir/killed/bin/agent-run"
  chmod +x "$tmpdir/killed/bin/agent-run"
  # On a terminal without a width, uutils stty (Ubuntu) prints one setting per line.
  # shellcheck disable=SC2016
  printf '%s\n' '. "$1"' 'agent_run claude || echo "code=$?"' 'stty -a | tr "\n" " "' >"$tmpdir/killed/session"
  out=$(ENV_DIR="$tmpdir/killed" script -qec "sh '$tmpdir/killed/session' '$ENV_PACKAGE_DIR/functions/agents'" /dev/null </dev/null)
  for want in 'code=137' 'claude was killed (signal 9)' "$(printf '\033[?1003l')" ' icanon'; do
    case $out in
      *"$want"*) ;;
      *) fail "a killed client did not restore the terminal: $want missing" ;;
    esac
  done
fi

mkdir -p "$tmpdir/units/bin"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "$AGENT_UNIT"\n' >"$tmpdir/units/bin/agent-run"
chmod +x "$tmpdir/units/bin/agent-run"
units=$(ENV_DIR="$tmpdir/units" sh -c '. "$1"; agent_run claude & agent_run claude & wait' sh "$ENV_PACKAGE_DIR/functions/agents" | sort -u | wc -l)
[ "$units" -eq 2 ] || fail 'two launches from one shell share a unit name'

if [ "$(uname -s)" = Linux ]; then
  mkdir "$tmpdir/journal"
  cat >"$tmpdir/journal/journalctl" <<'EOF'
#!/bin/sh
case "$*" in
  *' systemd-oomd '*)
    printf '%s\n' 'Marked /agents.slice/agent-claude-my-app-1-2.scope for killing due to memory pressure for /agents.slice being 91.15% > 80.00% for > 30s with reclaim activity' ;;
  -k*)
    for unit in other agent-claude-my-app-1-2; do
      printf '%s\n' '1.5 h kernel: memory: usage 16777216kB, limit 16777216kB, failcnt 1' \
        "1.5 h kernel: oom-kill:constraint=CONSTRAINT_MEMCG,task_memcg=/agents.slice/$unit.scope,task=node,pid=42,uid=1" \
        "1.5 h kernel: Memory cgroup out of memory: Killed process 42 (node) total-vm:1kB, anon-rss:9437184kB, file-rss:0kB, shmem-rss:0kB"
    done ;;
  *) printf '%s\n' 'agent-claude-my-app-1-2.scope: Consumed 1h CPU time over 2h wall clock time, 12.1G memory peak, 1M memory swap peak.' ;;
esac
EOF
  chmod +x "$tmpdir/journal/journalctl"
  report() { PATH="$tmpdir/journal:$PATH" "$ENV_PACKAGE_DIR/bin/agent-kill-report" "$@" 0; }
  out=$(report agent-claude-my-app-1-2 claude 0)
  case $out in
    *node*node*) fail "the kill report names another session's process" ;;
    *'node (my-app) used 9.0 GB, session limit 16.0 GB'*) ;;
    *) fail "the kill report misses the killed process: $out" ;;
  esac
  out=$(report agent-claude-my-app-1-2 claude 137)
  case $out in
    *'claude (my-app), the whole session'*'91% of the time'*'limit: 80% for 30s'*'peaked at 12.1G'*) ;;
    *) fail "the kill report misses the systemd-oomd kill: $out" ;;
  esac
  case $(report other claude 137) in
    *'killing claude itself, so something else'*node*) ;;
    *) fail 'the kill report blames the memory limit for a client it did not kill' ;;
  esac
  [ -z "$(report quiet claude 0)" ] || fail 'the kill report speaks up without a kill'
fi

printf '%s\n' 'agent-run: profiles, gateway fallback, isolation, CA, binary lookup, sandbox wrap and argument checks passed'
