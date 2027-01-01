#!/usr/bin/env bash
# OpenDeck profiles come from the repo but keep the live file's toggle and mute state per key.
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
dir="$repo/home/dot_config/opendeck/profiles/sd-EL18L1A02195"
render() {
  local t
  t=$(cat "$dir/modify_$1.json"; printf x)
  chezmoi --source "$repo" --override-data '{"host":"towerr"}' execute-template --with-stdin "${t%x}"
}

for p in Default Alt; do
  want="$repo/home/.chezmoitemplates/opendeck/$p.json"
  render "$p" < /dev/null > "$tmp/new.json"
  cmp -s "$tmp/new.json" "$want" || { echo "FAIL: $p without a live file is not the repo profile" >&2; exit 1; }
  render "$p" < "$want" > "$tmp/same.json"
  cmp -s "$tmp/same.json" "$want" || { echo "FAIL: $p rewrites an unchanged live file" >&2; exit 1; }
done

python3 -I - "$repo/home/.chezmoitemplates/opendeck/Default.json" "$tmp/live.json" <<'EOF'
import json, sys
p = json.load(open(sys.argv[1]))
toggle = p["keys"][0]
toggle["current_state"] = 1
toggle["children"][1]["current_state"] = 1
p["keys"][1]["current_state"] = 5
p["keys"][1]["settings"]["down"] = "stale-live-command"
toggle["action"]["name"] = "stale live name"
knob = p["sliders"][1]["settings"]
knob["mute_profile_index"] = 1 - knob["mute_profile_index"]
knob["icon_fa"] = "stale-live-icon"
json.dump(p, open(sys.argv[2], "w"), indent=2)
EOF
render Default < "$tmp/live.json" > "$tmp/out.json"

python3 -I - "$repo/home/.chezmoitemplates/opendeck/Default.json" "$tmp/out.json" <<'EOF'
import json, sys
want, out = (json.load(open(f)) for f in sys.argv[1:])
toggle = out["keys"][0]
assert toggle["current_state"] == 1, "live toggle state was not kept"
assert toggle["children"][1]["current_state"] == 1, "live state of a child action was not kept"
assert toggle["children"][0]["current_state"] == 0
assert out["keys"][1]["current_state"] == 0, "an out-of-range live state was kept"
assert out["keys"][1]["settings"] == want["keys"][1]["settings"], "settings must come from the repo"
assert toggle["action"]["name"] == want["keys"][0]["action"]["name"], "actions must come from the repo"
knob, base = out["sliders"][1]["settings"], want["sliders"][1]["settings"]
assert knob["mute_profile_index"] == 1 - base["mute_profile_index"], "live mute state was not kept"
knob["mute_profile_index"] = base["mute_profile_index"]
toggle["current_state"] = toggle["children"][1]["current_state"] = 0
assert out == want, "fields other than the live state differ from the repo"
EOF

src="$tmp/src"
live="$tmp/opendeck"
deck=sd-EL18L1A02195
mkdir -p "$src/.chezmoitemplates" "$src/dot_config" "$live/profiles/$deck" "$live/images/$deck/Default/Keypad.1.0" "$live/images/$deck/Default/Encoder.1.0"
cp -R "$repo/home/.chezmoitemplates/opendeck" "$src/.chezmoitemplates/"
cp -R "$repo/home/dot_config/opendeck" "$src/dot_config/"
cp -R "$src" "$tmp/before"
save() { python3 -I "$repo/scripts/opendeck-save.py" "$live" "$src"; }

[ -z "$(save)" ] || { echo "FAIL: saving without live profiles reported a change" >&2; exit 1; }
cp "$repo/home/.chezmoitemplates/opendeck/Alt.json" "$live/profiles/$deck/Alt.json"
python3 -I - "$repo/home/.chezmoitemplates/opendeck/Default.json" "$live/profiles/$deck/Default.json" <<'EOF'
import json, sys
p = json.load(open(sys.argv[1]))
p["keys"][0]["current_state"] = 1 - p["keys"][0]["current_state"]
knob = p["sliders"][1]["settings"]
knob["mute_profile_index"] = 1 - knob["mute_profile_index"]
json.dump(p, open(sys.argv[2], "w"), indent=2, ensure_ascii=False)
EOF
echo drawn > "$live/images/$deck/Default/Encoder.1.0/0.png"
if [ -n "$(save)" ] || ! diff -r "$tmp/before" "$src"; then echo "FAIL: toggle state, mute state or a drawn dial image was saved" >&2; exit 1; fi

python3 -I - "$live/profiles/$deck/Default.json" <<'EOF'
import json, sys
p = json.load(open(sys.argv[1]))
p["keys"][1]["settings"]["down"] = "edited in OpenDeck ♪"
json.dump(p, open(sys.argv[1], "w"), indent=2, ensure_ascii=False)
EOF
echo '<svg/>' > "$live/images/$deck/Default/Keypad.1.0/0.svg"
save > "$tmp/saved"
[ "$(wc -l < "$tmp/saved")" -eq 2 ] || { echo "FAIL: expected one profile and one icon to be saved" >&2; cat "$tmp/saved" >&2; exit 1; }
cmp "$live/images/$deck/Default/Keypad.1.0/0.svg" "$src/dot_config/opendeck/images/$deck/Default/Keypad.1.0/create_0.svg"
python3 -I - "$tmp/before" "$src" <<'EOF'
import json, sys
before, after = (json.load(open(f"{d}/.chezmoitemplates/opendeck/Default.json")) for d in sys.argv[1:])
assert after["keys"][1]["settings"]["down"] == "edited in OpenDeck ♪", "the edit was not saved"
after["keys"][1]["settings"] = before["keys"][1]["settings"]
assert after == before, "more than the edit was saved"
EOF
[ -z "$(save)" ] || { echo "FAIL: a second save reported a change" >&2; exit 1; }

cp "$src/.chezmoitemplates/opendeck/Default.json" "$tmp/kept.json"
echo '{' > "$live/profiles/$deck/Default.json"
if save 2>/dev/null; then echo "FAIL: a broken live profile was accepted" >&2; exit 1; fi
cmp "$tmp/kept.json" "$src/.chezmoitemplates/opendeck/Default.json"

echo "PASS: applying keeps live toggle and mute state; saving takes edits and icons, not state or drawn images"
