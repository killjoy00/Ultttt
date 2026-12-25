#!/usr/bin/env python3
"""Run `xcrun simctl` with a time limit, retrying once if it hangs.

Usage: simctl.py SECONDS ARGS...
A hung simulator command otherwise blocks the CI job until its own limit.
"""
import subprocess
import sys

seconds, command = int(sys.argv[1]), ["xcrun", "simctl", *sys.argv[2:]]
for attempt in (1, 2):
    print("Running:", *command, flush=True)
    try:
        sys.exit(subprocess.run(command, timeout=seconds).returncode)
    except subprocess.TimeoutExpired:
        print(f"No answer after {seconds} seconds (attempt {attempt})", flush=True)
sys.exit(124)
