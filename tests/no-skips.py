#!/usr/bin/env python3
"""Fails when a test could pass without running: self-skips, optional tools, unregistered tests, tolerated failures."""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LINUX_ONLY = """- run: '[ "$(uname -s)" = Linux ]'"""
NOT_IN_LEFTHOOK = {
    "agent-sandbox-probe.sh": "runs inside the sandbox, by hand",
    "brewfile-entries.sh": "needs brew, runs in the macOS CI job",
    "env-linux-smoke.sh": "run by env-smoke.sh",
    "migrate-to-chezmoi.sh": "slow, by hand",
}
# Shell code under test, not a decision of the test.
ALLOWED = {"  if command -v whence >/dev/null 2>&1; then"}
IN_TESTS = {
    "exits successfully early": r"(\|\||&&|\bif\b|\bcommand -v\b|\bskip).*\bexit 0\s*(;|\}|$)",
    "makes a tool optional": r"\bif\b.*\b(command -v|which|(?<!-)type)\b|command -v [^|]*&& *\w+=",
    "reports a skip": r"\bSKIP\b|\b(echo|printf|print)\b.*\bskipped\b|\bskip\(\)",
    "uses a framework skip": r"skipTest|unittest\.(skip|expectedFailure)|pytest\.(skip|importorskip|mark\.(skip|xfail))|\b(it|test|describe)\.(skip|todo|only|failing)\b",
}


def scan(name, text):
    for number, line in enumerate(text.splitlines(), 1):
        if line in ALLOWED:
            continue
        for what, pattern in IN_TESTS.items():
            if re.search(pattern, line):
                yield f"{name}:{number} {what}: {line.strip()}"


def lefthook(text):
    lines = text.splitlines()
    for number, line in enumerate(lines, 1):
        key = line.strip()
        if key.startswith("run:") and re.search(r"command -v|\bif\b|\|\||;|&&", key):
            yield f"lefthook.yml:{number} run must be one plain command: {key}"
        if "tests/" in key and key.startswith("run:") and not key.startswith("run: python3 scripts/run-test.py "):
            yield f"lefthook.yml:{number} must go through scripts/run-test.py: {key}"
        if re.match(r"(skip|exclude|exclude_tags):", key):
            yield f"lefthook.yml:{number} may not skip: {key}"
        if key.startswith("only:") and (key != "only:" or lines[number].strip() != LINUX_ONLY):
            yield f"lefthook.yml:{number} only the Linux condition is allowed"


def main():
    found = []
    hook = (ROOT / "lefthook.yml").read_text()
    ci = (ROOT / ".github/workflows/ci.yml").read_text()
    tests = [p for p in sorted((ROOT / "tests").iterdir()) if p.is_file()]
    plugin_tests = sorted((ROOT / "agents/plugins").glob("*/tests/*.test.ts*"))
    for path in tests + plugin_tests:
        if path != Path(__file__).resolve():
            found += scan(str(path.relative_to(ROOT)), path.read_text())
    found += lefthook(hook)
    for path in tests:
        if path.name not in NOT_IN_LEFTHOOK and f"tests/{path.name}" not in hook:
            found.append(f"tests/{path.name} is not in lefthook.yml, so nothing runs it")
    for path in plugin_tests:
        if f"claude plugin test {path.parent.parent.relative_to(ROOT)}" not in hook:
            found.append(f"{path.relative_to(ROOT)} is not in lefthook.yml, so nothing runs it")
    if "continue-on-error" in ci:
        found.append("ci.yml tolerates a failing step")

    for bad in ("command -v uv || { echo x; exit 0; }", "if command -v node; then", "command -v a && have_a=1", "echo 'SKIP: no'", "self.skipTest('x')", "it.skip('x')"):
        if not list(scan("self-test", bad)):
            found.append(f"the guard no longer detects: {bad}")
    if not list(lefthook("      run: if command -v claude; then x; fi")) or not list(lefthook("      skip: true")):
        found.append("the guard no longer detects a conditional lefthook entry")
    if found:
        print("no-skips: a test may not skip itself; install the tool or fix the test", *found, sep="\n  ", file=sys.stderr)
        sys.exit(1)
    print(f"PASS: {len(tests) + len(plugin_tests)} test files always run or fail")


main()
