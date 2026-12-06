#!/bin/sh
set -eu

repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
unset ANTHROPIC_BASE_URL ANTHROPIC_AUTH_TOKEN ANTHROPIC_API_KEY CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY \
  LITELLM_API LITELLM_API_KEY LITELLM_BASE_URL GITHUB_PERSONAL_ACCESS_TOKEN HF_TOKEN NODE_EXTRA_CA_CERTS \
  LAN_CA_PATH GH_TOKEN CLAUDE_BIN CODEX_BIN OMP_BIN OPENCODE_BIN
tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT HUP INT TERM
ENV_PACKAGE_DIR="$("$repo/scripts/render-home.sh" towerr "$tmpdir/render")/.config/env"
mkdir -p "$tmpdir/env/bin" "$tmpdir/bin" "$tmpdir/rbw" "$tmpdir/shim" "$tmpdir/sys"
# A PATH without a real bw or rbw, so no test can read the vault.
for tool in sh sed readlink tr cat uname dirname env mkdir id find; do
  ln -s "$(command -v "$tool")" "$tmpdir/sys/$tool"
done
env_dir=$tmpdir/env

ln -s "$ENV_PACKAGE_DIR/bin/agent-run" "$env_dir/bin/agent-run"
ln -s "$ENV_PACKAGE_DIR/bin/agent-sandbox" "$env_dir/bin/agent-sandbox"
ln -s "$ENV_PACKAGE_DIR/bin/vault-env" "$env_dir/bin/vault-env"
ln -s "$ENV_PACKAGE_DIR/bin/vault-unlock" "$env_dir/bin/vault-unlock"
ln -s "$ENV_PACKAGE_DIR/lib" "$env_dir/lib"
ln -s "$ENV_PACKAGE_DIR/secrets" "$env_dir/secrets"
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
  "gh_token=${GH_TOKEN:-}" "ca=${NODE_EXTRA_CA_CERTS:-}" "custom=${ANTHROPIC_CUSTOM_MODEL_OPTION:-}" "args=$*"
EOF
chmod +x "$env_dir/bin/local-agents-token" "$tmpdir/rbw/rbw" "$tmpdir/bin/agent"
for name in claude codex omp opencode; do
  ln -s agent "$tmpdir/bin/$name"
done
ln -s "$env_dir/bin/agent-run" "$tmpdir/shim/omp"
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

out=$(PATH=$with_rbw omp run 'a b')
expect "$out" name omp omp
expect "$out" litellm_key secret-local-agents omp
expect "$out" github secret-gh-cli omp
expect "$out" args 'run a b' omp
out=$(PATH=$with_rbw oc --version)
expect "$out" name opencode oc
expect "$out" litellm_key secret-local-agents oc

out=$(PATH=$without_rbw omp)
expect "$out" litellm_key token-file 'omp without rbw'
expect "$out" github '' 'omp without rbw'
out=$(PATH=$without_rbw claude)
expect "$out" token token-file 'claude without rbw'
if PATH=$without_rbw claude_hass >/dev/null 2>&1; then fail 'claude-hass fell back to the local-agents token'; fi
out=$(PATH="$tmpdir/rel:$without_rbw" opencode)
expect "$out" name opencode 'relative symlink resolves past agent-run'
for bad in nope ''; do
  set +e
  PATH=$with_rbw "$env_dir/bin/agent-run" $bad >/dev/null 2>&1
  status=$?
  set -e
  [ "$status" = 2 ] || fail "agent-run '$bad' exited $status, want 2"
done

printf '#!/bin/sh\nexit 1\n' > "$env_dir/bin/local-agents-token"
if PATH=$without_rbw omp >/dev/null 2>&1; then fail 'omp launched without a gateway key'; fi
out=$(PATH=$without_rbw codex)
expect "$out" litellm '' 'codex without any key'

: > "$tmpdir/ca.pem"
out=$(PATH=$with_rbw LAN_CA_PATH="$tmpdir/ca.pem" codex)
expect "$out" ca "$tmpdir/ca.pem" 'LAN CA'
out=$(PATH=$with_rbw NODE_EXTRA_CA_CERTS=/inherited.pem LAN_CA_PATH="$tmpdir/ca.pem" codex)
expect "$out" ca /inherited.pem 'inherited CA'

mkdir "$tmpdir/bwrap" "$tmpdir/profiles" "$tmpdir/home" "$tmpdir/work"
printf '%s\n' '# comment' 'rw ~/proj' 'ro ~/.config/env' 'ro %r/agent-vault' 'setenv FOO bar baz' 'unsetenv SSH_AUTH_SOCK' > "$tmpdir/profiles/claude.paths"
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
sandboxed() {
  (cd "$tmpdir/work" && AGENT_SANDBOX_PROFILES="$tmpdir/profiles" XDG_RUNTIME_DIR="$tmpdir/rt" "$@")
}
has() {
  case $(field "$1" bwrap) in
    *"$2"*) ;;
    *) fail "$3: bwrap arguments lack '$2'" ;;
  esac
}

out=$(PATH=$with_bwrap sandboxed claude --model m)
has "$out" "--tmpfs $HOME " 'claude in the sandbox'
has "$out" "--bind-try $HOME/proj $HOME/proj " 'claude in the sandbox'
has "$out" "--ro-bind-try $HOME/.config/env $HOME/.config/env " 'claude in the sandbox'
has "$out" "--ro-bind-try $tmpdir/rt/agent-vault $tmpdir/rt/agent-vault " 'claude in the sandbox'
has "$out" "--bind $tmpdir/work $tmpdir/work " 'claude in the sandbox'
has "$out" "--remount-ro $HOME " 'claude in the sandbox'
has "$out" '--setenv FOO bar baz ' 'claude in the sandbox'
has "$out" '--unsetenv SSH_AUTH_SOCK ' 'claude in the sandbox'
has "$out" '--unshare-pid ' 'claude in the sandbox'
has "$out" " -- $tmpdir/bin/claude --model m" 'claude in the sandbox'
expect "$out" args '--model m' 'claude in the sandbox'
expect "$out" gh_token secret-gh-cli 'claude in the sandbox'
out=$(PATH=$with_bwrap GH_TOKEN=mine sandboxed claude)
expect "$out" gh_token mine 'inherited GH_TOKEN in the sandbox'
out=$(PATH=$with_rbw claude)
expect "$out" gh_token '' 'claude outside the sandbox'
out=$(PATH=$with_bwrap sandboxed claude_hass x)
has "$out" " -- $tmpdir/bin/claude x" 'claude-hass in the sandbox'
out=$(PATH=$with_bwrap sandboxed codex exec x)
expect "$out" bwrap '' 'codex without a profile'
expect "$out" name codex 'codex without a profile'

out=$(PATH=$with_bwrap AGENT_SANDBOX=0 sandboxed claude 2>"$tmpdir/err")
expect "$out" bwrap '' 'AGENT_SANDBOX=0'
expect "$out" name claude 'AGENT_SANDBOX=0'
grep -q 'agent-run: sandbox disabled' "$tmpdir/err" || fail 'AGENT_SANDBOX=0 gave no warning'

set +e
out=$(PATH=$with_rbw sandboxed claude 2>"$tmpdir/err")
status=$?
set -e
[ "$status" = 1 ] || fail "claude without bwrap exited $status, want 1"
[ -z "$out" ] || fail 'claude ran without bwrap'
grep -q 'agent-run: bwrap not found' "$tmpdir/err" || fail 'missing bwrap gave no message'

printf '%s\n' 'rw ~/proj' 'exec ~/x' > "$tmpdir/profiles/claude.paths"
set +e
out=$(PATH=$with_bwrap sandboxed claude 2>"$tmpdir/err")
status=$?
set -e
[ "$status" = 1 ] || fail "a bad profile line exited $status, want 1"
[ -z "$out" ] || fail 'claude ran with a bad profile line'
grep -q "agent-sandbox: $tmpdir/profiles/claude.paths: unknown line: exec ~/x" "$tmpdir/err" || fail 'a bad profile line gave no message'
printf '%s\n' 'rw ~/proj' > "$tmpdir/profiles/claude.paths"

set +e
out=$(cd "$tmpdir/home" && PATH=$with_bwrap HOME="$tmpdir/home" AGENT_SANDBOX_PROFILES="$tmpdir/profiles" claude 2>"$tmpdir/err")
status=$?
set -e
[ "$status" = 1 ] || fail "claude in \$HOME exited $status, want 1"
[ -z "$out" ] || fail 'claude ran with the home directory as the work directory'
grep -q "agent-run: refusing to sandbox $tmpdir/home as the work directory" "$tmpdir/err" ||
  fail 'the home directory as the work directory gave no message'

out=$(PATH=$with_rbw OMP_BIN="$tmpdir/bin/codex" omp)
expect "$out" name codex 'OMP_BIN override'
rm "$tmpdir/bin/omp"
set +e
PATH=$with_rbw omp >/dev/null 2>&1
status=$?
set -e
[ "$status" = 127 ] || fail "missing omp binary exited $status, want 127"

printf '%s\n' 'agent-run: profiles, gateway fallback, isolation, CA, binary lookup, sandbox wrap and argument checks passed'
