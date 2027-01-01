#!/usr/bin/env python3
"""Save edits made in OpenDeck to the dotfiles: opendeck-save.py [LIVE_DIR] [SOURCE_DIR]

Key states and DeckWeaver's mute states keep their value from the repo, and the dial images DeckWeaver draws are left out.
"""
import json
import os
import sys
from pathlib import Path

DRAWS_ITS_IMAGES = "com.designgears.deckweaver.sdPlugin"


def controls(profile):
    for control in profile["keys"] + profile["sliders"]:
        if control:
            yield control
            yield from control.get("children") or []


def keep_runtime_state(live, base):
    known = {c["context"]: c for c in controls(base)}
    for control in controls(live):
        old = known.get(control["context"])
        if not old or old["action"]["uuid"] != control["action"]["uuid"]:
            continue
        if old["current_state"] < len(control["states"]):
            control["current_state"] = old["current_state"]
        settings, before = control["settings"], old["settings"]
        if isinstance(settings, dict) and isinstance(before, dict) and "mute_profile_index" in settings:
            settings["mute_profile_index"] = before.get("mute_profile_index", settings["mute_profile_index"])


def write(path, data):
    if path.exists() and path.read_bytes() == data:
        return False
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".new")
    tmp.write_bytes(data)
    os.replace(tmp, path)
    return True


def save(live_dir, source):
    saved = []
    for template in sorted((source / "dot_config/opendeck/profiles").glob("*/modify_*.json")):
        device, name = template.parent.name, template.stem[len("modify_"):]
        live_file = live_dir / "profiles" / device / f"{name}.json"
        if not live_file.exists():
            continue
        base_file = source / ".chezmoitemplates/opendeck" / f"{name}.json"
        live = json.loads(live_file.read_text())
        keep_runtime_state(live, json.loads(base_file.read_text()))
        if write(base_file, json.dumps(live, indent=2, ensure_ascii=False).encode()):
            saved.append(f"profile {name}")
        for control in controls(live):
            if control["action"]["plugin"] == DRAWS_ITS_IMAGES:
                continue
            folder = Path(device, name, control["context"])
            for image in {state["image"] for state in control["states"]}:
                file = live_dir / "images" / folder / image
                target = source / "dot_config/opendeck/images" / folder / f"create_{image}"
                if "/" not in image and file.is_file() and write(target, file.read_bytes()):
                    saved.append(f"image {folder / image}")
    return saved


if __name__ == "__main__":
    args = [Path(a) for a in sys.argv[1:]]
    config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    live_dir = args[0] if args else config / "opendeck"
    source = args[1] if len(args) > 1 else Path(__file__).resolve().parent.parent / "home"
    for item in save(live_dir, source):
        print(f"opendeck: saved {item}")
