#!/usr/bin/env python3
"""Capture real Android screens for the Google Play listing on a test emulator.

Every pixel comes from the running app. Games are loaded through the app's own saved-game
file (debug builds only), so the app has no screenshot code. The online screen only lists
this new guest's matches; no match is created. Requires adb and an installed debug build
made with the public online address.
"""
import io
import json
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path
from xml.sax.saxutils import escape

from PIL import Image

OUTPUT = Path(__file__).parent / "screenshots"
PACKAGE = "com.killjoy00.ultttt"
# The staged game from the iPhone screenshots. After 44 moves X can win the match.
MOVES = [
    (0, 7), (7, 4), (4, 1), (1, 7), (7, 8), (8, 2), (2, 3), (3, 2), (2, 7), (7, 1), (1, 3),
    (3, 3), (3, 1), (1, 2), (2, 5), (5, 0), (0, 6), (6, 1), (1, 6), (6, 5), (5, 4), (4, 0),
    (0, 8), (8, 5), (5, 8), (8, 8), (2, 4), (4, 2), (1, 4), (4, 6), (6, 8), (4, 3), (3, 5),
    (5, 2), (6, 0), (7, 7), (1, 1), (1, 8), (3, 7), (3, 0), (6, 7), (6, 4), (3, 4), (5, 6),
]


def adb(*args, **options):
    return subprocess.run(["adb", *args], check=True, stdout=subprocess.PIPE, timeout=60, **options).stdout


def nodes():
    adb("shell", "uiautomator", "dump", "/sdcard/window.xml")
    tree = ET.fromstring(adb("exec-out", "cat", "/sdcard/window.xml").decode("utf-8"))
    return [n.attrib for n in tree.iter("node")]


def tap_node(node):
    a, b, c, d = map(int, re.findall(r"\d+", node["bounds"]))
    adb("shell", "input", "tap", str((a + c) // 2), str((b + d) // 2))


def dismiss_frozen(tree):
    """A slow emulator can freeze its own launcher. Close that notice, never one about this app."""
    notice = next((n["text"] for n in tree if "responding" in n.get("text", "")), None)
    if notice is None:
        return False
    if "Tic Tac Toe" in notice:
        raise SystemExit("The app froze: " + notice)
    print("Closing notice:", notice, flush=True)
    tap_node(next(n for n in tree if n.get("text") == "Wait"))
    return True


def find(label):
    """Wait for a control or text whose label starts with `label`."""
    for _ in range(30):
        try:
            tree = nodes()
        except (subprocess.CalledProcessError, ET.ParseError):
            tree = []
        for node in tree:
            if node.get("package") == PACKAGE and any(
                    node.get(k, "").startswith(label) for k in ("text", "content-desc")):
                return node, tree
        dismiss_frozen(tree)
        time.sleep(1)
    raise SystemExit(f"Missing on screen: {label!r}. Seen: " + repr([n.get("text") for n in tree if n.get("text")]))


def tap(label):
    tap_node(find(label)[0])


def stage(moves=0, mode="SOLO", difficulty="HARD", appearance="LIGHT", tutorial=True):
    session = json.dumps({
        "moves": [{"board": b, "cell": c} for b, c in MOVES[:moves]], "mode": mode,
        "difficulty": difficulty, "xWins": 2, "oWins": 2, "draws": 0,
        "creditedFinishedGame": False, "gameId": "store-pictures"})
    prefs = ("<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<map>"
             f'<string name="session">{escape(session, {chr(34): "&quot;"})}</string>'
             f'<string name="appearance">{appearance}</string>'
             f'<boolean name="tutorial-completed" value="{str(tutorial).lower()}" /></map>')
    adb("shell", "pm", "clear", PACKAGE)
    adb("shell", f"run-as {PACKAGE} sh -c 'mkdir -p shared_prefs && cat > shared_prefs/ultimate-ttt-android-v1.xml'",
        input=prefs.encode())
    adb("shell", "am", "start", "-W", "-n", PACKAGE + "/.MainActivity")


def status_bar_is_tidy(png):
    """The staged bar is empty between "10:00" and the Wi-Fi icon; a real one has more icons there."""
    low, high = Image.open(io.BytesIO(png)).convert("L").crop((178, 40, 925, 110)).getextrema()
    return high - low < 24


def capture(name, *labels, attempt=0):
    clean_status_bar(attempt)
    for label in labels:
        _, tree = find(label)
    seen = [n.get("text", "") for n in tree]
    if any("Tic/Tac" in text or "Test Ad" in text for text in seen):
        raise SystemExit(f"{name}: unwanted text on screen: {seen}")
    time.sleep(1)
    png = adb("exec-out", "screencap", "-p")
    if dismiss_frozen(nodes()):  # It may have covered the picture just taken.
        return capture(name, *labels, attempt=attempt)
    if png[:8] != b"\x89PNG\r\n\x1a\n":
        raise SystemExit("No picture for " + name)
    if not status_bar_is_tidy(png):
        (OUTPUT / f"refused-{name}-{attempt}.png").write_bytes(png)
        print("Untidy status bar, attempt", attempt + 1, flush=True)
        if attempt == 5:
            raise SystemExit("The status bar was never tidied for " + name)
        time.sleep(3)
        return capture(name, *labels, attempt=attempt + 1)
    (OUTPUT / (name + ".png")).write_bytes(png)
    print("Captured", name, len(png), "bytes", flush=True)


def clean_status_bar(attempt):
    """Google asks for a tidy status bar. A busy emulator can miss the setting, so retries reset it."""
    if attempt == 2:
        # Still untidy: restart the status bar itself. This emulator image allows root.
        print("Restarting the emulator's status bar", flush=True)
        adb("root")
        adb("wait-for-device")
        adb("shell", "pkill -f com.android.systemui || true")
        time.sleep(15)
    if attempt:
        adb("shell", "settings", "put", "global", "sysui_demo_allowed", "0")
        time.sleep(1)
    adb("shell", "settings", "put", "global", "sysui_demo_allowed", "1")
    time.sleep(1)
    for extra in ("enter", "clock -e hhmm 1000", "battery -e level 100 -e plugged false",
                  "network -e wifi show -e level 4 -e fully true", "network -e mobile hide",
                  "notifications -e visible false"):
        adb("shell", "am broadcast -a com.android.systemui.demo -e command " + extra)


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    stage(44)
    capture("nearwin", "Tic Tac Toe", "X to play", "Vs computer")
    stage(22, difficulty="MEDIUM")
    capture("board", "Tic Tac Toe", "Play in the", "Vs computer")
    stage(32, mode="TWO_PLAYER")
    capture("friend", "Tic Tac Toe", "X to play", "Two players")
    stage(38, appearance="DARK")
    capture("computer", "Tic Tac Toe", "X to play", "Vs computer")
    stage()
    tap("Play online")
    capture("online", "Find an opponent", "Invite a friend", "No games yet")
    stage(tutorial=False)
    tap("Top left board, Center square")
    capture("practice", "Your move chooses their board", "Now place O")


if __name__ == "__main__":
    sys.exit(main())
