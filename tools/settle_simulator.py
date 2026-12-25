#!/usr/bin/env python3
"""Boot a simulator, then wait until it responds quickly.

Usage: settle_simulator.py UDID [MAX_SECONDS]
A simulator reports "booted" while it is still setting itself up. On a CI Mac
that work can delay a single tap past XCTest's 30 second limit, or stall the
machine. Screenshots take 10 to 60 seconds then, and about a second afterwards.
The load average was still over 300 when screenshots first became quick, so that
has to come down too.
"""
import os
import subprocess
import sys
import tempfile
import time

FAST, QUIET, NEEDED, PAUSE = 3.0, 130, 4, 5


def screenshot_seconds(udid, path):
    start = time.monotonic()
    try:
        done = subprocess.run(["xcrun", "simctl", "io", udid, "screenshot", path], timeout=60,
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0
    except subprocess.TimeoutExpired:
        done = False
    return time.monotonic() - start, done


def main(udid, limit="720"):
    simctl = os.path.join(os.path.dirname(os.path.abspath(__file__)), "simctl.py")
    subprocess.run([sys.executable, simctl, "120", "boot", udid])  # bootstatus -b boots it if this did not.
    subprocess.run([sys.executable, simctl, "300", "bootstatus", udid, "-b"], check=True)
    start, streak = time.monotonic(), 0
    with tempfile.TemporaryDirectory() as folder:
        while time.monotonic() - start < int(limit):
            took, done = screenshot_seconds(udid, os.path.join(folder, "probe.png"))
            load = os.getloadavg()[0]
            streak = streak + 1 if done and took <= FAST and load <= QUIET else 0
            print(f"[{time.monotonic() - start:.0f}s] screenshot {took:.1f}s{'' if done else ' (failed)'}; "
                  f"load {load:.0f}", flush=True)
            if streak == NEEDED:
                print("The simulator has settled.")
                return
            time.sleep(PAUSE)
    print(f"::warning::The simulator was still slow after {limit} seconds; continuing anyway")


if __name__ == "__main__":
    main(*sys.argv[1:])
