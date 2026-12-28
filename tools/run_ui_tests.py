#!/usr/bin/env python3
"""Run named UI tests on a booted simulator without letting them take down the Mac.

Usage: run_ui_tests.py RESULT_NAME SECONDS TEST...
Needs UDID, DERIVED_DATA and RUNNER_TEMP. The Simulator puts no memory limit on
an app, so runaway memory can freeze a CI machine and lose every log. This logs
memory use, and samples and stops the app if it grows past what a phone allows.
"""
import os
import signal
import subprocess
import sys
import time

APP = "/UltimateTTT.app/UltimateTTT"
LIMIT_MB = 1500
# Apple's background photo analysis. It took two of the three cores for minutes
# at a time, and every UI query timed out until it was done.
BACKGROUND = {"mediaanalysisd"}


def processes():
    rows = subprocess.run(["ps", "-axo", "pid=,rss=,%cpu=,comm="], stdout=subprocess.PIPE, text=True, timeout=30).stdout
    found = []
    for row in rows.splitlines():
        pid, rss, cpu, name = row.split(None, 3)
        found.append((int(rss) // 1024, int(pid), name, float(cpu)))
    return sorted(found, reverse=True)


def main(name, seconds, *tests):
    bundle = os.path.join(os.environ["RUNNER_TEMP"], name + ".xcresult")
    command = ["xcodebuild", "test-without-building", "-project", "UltimateTTT.xcodeproj",
               "-scheme", "UltimateTTT", "-configuration", "Debug",
               "-destination", "platform=iOS Simulator,id=" + os.environ["UDID"],
               "-derivedDataPath", os.environ["DERIVED_DATA"], "-resultBundlePath", bundle,
               "-parallel-testing-enabled", "NO", "-collect-test-diagnostics", "never",
               "-test-timeouts-enabled", "YES", "-default-test-execution-time-allowance", "1800",
               "-maximum-test-execution-time-allowance", "1800",
               *("-only-testing:UltimateTTTUITests/" + t for t in tests), "CODE_SIGNING_ALLOWED=NO"]
    start, last_report, problem, paused = time.time(), 0, None, set()
    run = subprocess.Popen(command, start_new_session=True)
    while run.poll() is None:
        time.sleep(2)
        try:
            table = processes()
        except subprocess.TimeoutExpired:
            continue
        for _, pid, process, cpu in table:
            if os.path.basename(process) in BACKGROUND and pid not in paused:
                try:
                    os.kill(pid, signal.SIGSTOP)
                    print(f"Paused {process} ({cpu:.0f}% CPU)", flush=True)
                except (ProcessLookupError, PermissionError) as error:
                    print(f"Could not pause {process}: {error}", flush=True)
                paused.add(pid)
        app = next((p for p in table if p[2].endswith(APP)), None)
        if app and app[0] > LIMIT_MB:
            problem = f"The app reached {app[0]} MB"
            print(f"::error::{problem}", flush=True)
            subprocess.run(["sample", str(app[1]), "2", "-mayDie"], timeout=60, check=False)
            os.kill(app[1], signal.SIGKILL)
        elapsed = time.time() - start
        if elapsed - last_report >= 20:
            last_report = elapsed
            top = ", ".join(f"{os.path.basename(p[2])} {p[0]}" for p in table[:4])
            busy = ", ".join(f"{os.path.basename(p[2])} {p[3]:.0f}%" for p in sorted(table, key=lambda p: -p[3])[:4])
            swap = subprocess.run(["sysctl", "-n", "vm.swapusage"], stdout=subprocess.PIPE, text=True).stdout.split()
            print(f"[{elapsed:.0f}s] app {app[0] if app else 0} MB; total {sum(p[0] for p in table)} MB; "
                  f"swap {swap[5] if len(swap) > 5 else '?'}; memory: {top}; CPU: {busy}", flush=True)
        if elapsed > int(seconds):
            problem = f"Tests did not finish in {seconds} seconds"
            print(f"::error::{problem}", flush=True)
            if app:
                subprocess.run(["sample", str(app[1]), "2", "-mayDie"], timeout=60, check=False)
            os.killpg(run.pid, signal.SIGKILL)
            break
    code = run.wait()
    sys.exit(1 if problem else code)


if __name__ == "__main__":
    main(*sys.argv[1:])
