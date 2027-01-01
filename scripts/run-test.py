#!/usr/bin/env python3
"""Usage: scripts/run-test.py <command...>   Run one test, and fail it if it takes over 90 seconds or leaves processes behind."""
import os
import signal
import subprocess
import sys
import tempfile
import time

LIMIT = float(os.environ.get("TEST_LIMIT", "90"))


def alive(group):
    try:
        os.killpg(group, 0)
    except (ProcessLookupError, PermissionError):
        return False
    return True


def members(group):
    table = subprocess.run(["ps", "-A", "-o", "pgid=,pid=,args="], capture_output=True, text=True).stdout
    return [line.split(None, 1)[1][:150] for line in table.splitlines() if line.split(None, 1)[0] == str(group)]


def main():
    problem = None
    # A file, not a pipe: lefthook waits until every process holding its pipe has exited.
    with tempfile.TemporaryFile() as output:
        test = subprocess.Popen(sys.argv[1:], stdin=subprocess.DEVNULL, stdout=output, stderr=output, start_new_session=True)
        try:
            code = test.wait(LIMIT)
        except subprocess.TimeoutExpired:
            code, problem = 1, f"still running after {LIMIT:g}s"
        else:
            deadline = time.monotonic() + 1
            while alive(test.pid) and time.monotonic() < deadline:
                time.sleep(0.05)
            if alive(test.pid):
                code, problem = code or 1, "left processes behind"
        if problem:
            problem = "\n  ".join([f"FAIL: {' '.join(sys.argv[1:])}: {problem}", *members(test.pid)])
            if alive(test.pid):
                os.killpg(test.pid, signal.SIGKILL)
            test.wait()
        output.seek(0)
        sys.stdout.buffer.write(output.read())
        sys.stdout.flush()
    if problem:
        print(problem, file=sys.stderr)
    sys.exit(code if code >= 0 else 128 - code)


main()
