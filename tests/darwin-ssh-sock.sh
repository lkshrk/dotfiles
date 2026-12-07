#!/bin/sh
# Usage: tests/darwin-ssh-sock.sh   os/darwin.sh hands SSH_AUTH_SOCK to rbw only on a Mac that has rbw.
set -eu

repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
env_dir=$repo/home/dot_config/env
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }

launchd=/var/run/com.apple.launchd.example/Listeners
mkdir -p "$tmp/with/bin" "$tmp/without/bin" "$tmp/home"
printf '#!/bin/sh\n' > "$tmp/with/bin/rbw"
chmod +x "$tmp/with/bin/rbw"

sock_after() {
  HOME=$tmp/home TMPDIR=$tmp HOMEBREW_PREFIX=$1 SSH_AUTH_SOCK=$2 PATH=$tmp/none /bin/sh -c '
    . "$0/lib/path.sh"; . "$0/lib/ssh-agent-sock.sh"; . "$0/os/darwin.sh"
    printf "%s\n" "${SSH_AUTH_SOCK:-}"' "$env_dir"
}

got=$(sock_after "$tmp/without" "$launchd")
[ "$got" = "$launchd" ] || fail "without rbw the launchd agent was replaced by $got"
got=$(sock_after "$tmp/without" "")
[ -z "$got" ] || fail "without rbw an empty SSH_AUTH_SOCK became $got"

case $(sock_after "$tmp/with" "$launchd") in
  */rbw-*/ssh-agent-socket) ;;
  *) fail "with rbw the launchd agent was kept" ;;
esac
case $(sock_after "$tmp/with" "") in
  */rbw-*/ssh-agent-socket) ;;
  *) fail "with rbw an empty SSH_AUTH_SOCK stayed empty" ;;
esac
[ "$(sock_after "$tmp/with" /custom/agent.sock)" = /custom/agent.sock ] || fail "a custom agent socket was replaced"

echo "PASS: darwin SSH_AUTH_SOCK"
