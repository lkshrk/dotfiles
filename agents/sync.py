#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["tomlkit==0.13.3"]
# ///
"""Install the agent skills, Claude plugins and MCP servers described by the JSON on stdin (home/.chezmoidata/agents.yaml)."""
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

import tomlkit

HOME = Path.home()
STORE = HOME / ".local/share/agent-skills"
SKILL_DIRS = {"claude": HOME / ".claude/skills", "agents": HOME / ".agents/skills"}
PLUGINS = Path(__file__).resolve().parent / "plugins"
MARKETPLACE = "dotfiles"


def say(text):
    print(f"agents: {text}", flush=True)


def write(path, text):
    """Replace the file atomically, through a symlink and with its mode kept."""
    path = path.resolve()
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".agents-sync")
    tmp.touch(mode=0o600)
    tmp.write_text(text)
    tmp.chmod(path.stat().st_mode & 0o777 if path.exists() else 0o600)
    tmp.replace(path)


def read_json(path):
    return json.loads(path.read_text()) if path.exists() and path.read_text().strip() else {}


def claude(*args):
    done = subprocess.run(["claude", *args], stdin=subprocess.DEVNULL, capture_output=True, text=True)
    if done.returncode:
        sys.exit(f"agents: claude {' '.join(args[:3])} failed: {(done.stderr or done.stdout).strip()}")


def sync_skills(repos):
    wanted = {}
    for repo, spec in repos.items():
        base = STORE / repo / spec["dir"]
        names = spec["names"]
        if names == ["*"]:
            names = sorted(p.parent.name for p in base.glob("*/SKILL.md"))
        for name in names:
            if not (base / name / "SKILL.md").is_file():
                sys.exit(f"agents: {base / name} has no SKILL.md")
            for client in spec["clients"]:
                wanted[SKILL_DIRS[client] / name] = base / name
    lock = HOME / ".apm/apm.lock.yaml"
    from_apm = set(lock.read_text().split()) if lock.exists() else set()
    for link, target in wanted.items():
        if link.is_symlink():
            if Path(os.readlink(link)) == target:
                continue
            if STORE not in Path(os.readlink(link)).parents:
                sys.exit(f"agents: {link} is a link to somewhere else; remove it first")
            link.unlink()
        elif link.exists():
            if str(link.relative_to(HOME)) not in from_apm:
                sys.exit(f"agents: {link} exists and is not ours; move it away first")
            shutil.rmtree(link)
        link.parent.mkdir(parents=True, exist_ok=True)
        link.symlink_to(target)
        say(f"linked {link}")
    for folder in SKILL_DIRS.values():
        for link in folder.glob("*"):
            if link.is_symlink() and STORE in Path(os.readlink(link)).parents and link not in wanted:
                link.unlink()
                say(f"removed {link}")


def installed_plugins():
    found = read_json(HOME / ".claude/plugins/installed_plugins.json").get("plugins", {})
    return {name: entry for name, entries in found.items() for entry in entries if entry.get("scope") == "user"}


def sync_plugins():
    catalog = read_json(PLUGINS / ".claude-plugin/marketplace.json")["plugins"]
    known = read_json(HOME / ".claude/plugins/known_marketplaces.json")
    if known.get(MARKETPLACE, {}).get("source", {}).get("path") != str(PLUGINS):
        if MARKETPLACE in known:
            claude("plugin", "marketplace", "remove", MARKETPLACE)
        claude("plugin", "marketplace", "add", str(PLUGINS))
    installed = installed_plugins()
    wanted = {f"{p['name']}@{MARKETPLACE}": p["source"] for p in catalog}
    for name, source in wanted.items():
        sha = source.get("sha") if isinstance(source, dict) else None
        if name in installed:
            if sha is None or installed[name].get("gitCommitSha") == sha:
                continue
            # `plugin update` skips a new commit whose manifest version is unchanged.
            claude("plugin", "uninstall", "--keep-data", name)
        claude("plugin", "install", name)
        say(f"installed {name}")
    for name in installed:
        if name.endswith(f"@{MARKETPLACE}") and name not in wanted:
            claude("plugin", "uninstall", name)
            say(f"removed {name}")


def claude_entry(spec):
    if "url" not in spec:
        return {"type": "stdio", "command": spec["command"], "args": spec.get("args", []), "env": spec.get("env", {})}
    headers = {key: f"${{{var}}}" for key, var in spec.get("header_env", {}).items()}
    if "bearer_env" in spec:
        headers["Authorization"] = f"Bearer ${{{spec['bearer_env']}}}"
    return {"type": "http", "url": spec["url"], "headers": headers}


def sync_claude_mcp(servers, retired):
    current = read_json(HOME / ".claude.json").get("mcpServers", {})
    for name, spec in servers.items():
        want = claude_entry(spec)
        have = current.get(name)
        if have is not None:
            if {key: have.get(key, type(value)()) for key, value in want.items()} == want:
                continue
            claude("mcp", "remove", "--scope", "user", name)
        claude("mcp", "add-json", "--scope", "user", name, json.dumps({k: v for k, v in want.items() if v}))
        say(f"set MCP server {name} for Claude")
    for name in retired:
        if name in current:
            claude("mcp", "remove", "--scope", "user", name)
            say(f"removed MCP server {name} from Claude")


def sync_codex_mcp(servers, retired):
    path = HOME / ".codex/config.toml"
    before = path.read_text() if path.exists() else ""
    doc = tomlkit.parse(before)
    table = doc.setdefault("mcp_servers", tomlkit.table(is_super_table=True))
    for name in retired:
        table.pop(name, None)
    for name, spec in servers.items():
        if "url" in spec:
            want = {"url": spec["url"], "bearer_token_env_var": spec.get("bearer_env"), "env_http_headers": spec.get("header_env")}
            other = ("command", "args")
        else:
            want = {"command": spec["command"], "args": spec.get("args"), "env": spec.get("env")}
            other = ("url", "bearer_token_env_var", "env_http_headers")
        # Codex and the user keep approvals and timeouts in the same entry: only connection keys are ours.
        if name not in table:
            table[name] = tomlkit.table()
            want |= spec.get("codex_defaults", {})
        entry = table[name]
        for key in other:
            entry.pop(key, None)
        for key, value in want.items():
            if isinstance(value, dict) and key in entry:
                for inner, text in value.items():
                    if entry[key].get(inner) != text:
                        entry[key][inner] = text
            elif value is not None and entry.get(key) != value:
                entry[key] = value
    after = tomlkit.dumps(doc)
    if tomlkit.parse(after).unwrap() != tomlkit.parse(before).unwrap():
        write(path, after)
        say("updated MCP servers in Codex's config")


def drop_apm():
    for name in [n for n in installed_plugins() if "@apm-u-" in n]:
        claude("plugin", "uninstall", name)
        say(f"removed {name}")
    for name in read_json(HOME / ".claude/plugins/known_marketplaces.json"):
        if name.startswith("apm-u-"):
            claude("plugin", "marketplace", "remove", name)
    # APM wrote these itself, so they can exist without an install record.
    settings = HOME / ".claude/settings.json"
    data = read_json(settings)
    stale = [(k, n) for k in ("enabledPlugins", "extraKnownMarketplaces") for n in data.get(k, {}) if n.split("@")[-1].startswith("apm-u-")]
    for key, name in stale:
        del data[key][name]
    if stale:
        write(settings, json.dumps(data, indent=2, ensure_ascii=False) + "\n")
    folder = HOME / ".agents/plugins"
    if read_json(folder / ".claude-plugin/marketplace.json").get("name", "").startswith("apm-u-"):
        shutil.rmtree(folder)
    config = HOME / ".config/opencode/opencode.json"
    data = read_json(config)
    if (HOME / ".apm/apm.lock.yaml").exists() and "mcp" in data:
        for name in ("github", "litellm-tools"):
            data["mcp"].pop(name, None)
        if not data["mcp"]:
            del data["mcp"]
        write(config, json.dumps(data, indent=2) + "\n")


def main():
    agents = json.load(sys.stdin)
    per_client = {c: {n: s for n, s in agents["mcp"].items() if c in s["clients"]} for c in ("claude", "codex")}
    sync_skills(agents["skills"])
    if shutil.which("codex"):
        sync_codex_mcp(per_client["codex"], agents["retired_mcp"])
    if shutil.which("claude"):
        sync_plugins()
        sync_claude_mcp(per_client["claude"], agents["retired_mcp"])
        drop_apm()


main()
