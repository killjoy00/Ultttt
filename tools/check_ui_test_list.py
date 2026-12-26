#!/usr/bin/env python3
"""Fail if a UI test exists that the workflow does not run by name."""
from pathlib import Path
import re
import sys

workflow = Path(".github/workflows/board-contrast-qa.yml").read_text()
missing = []
for file in sorted(Path("UITests").glob("*.swift")):
    text = file.read_text()
    suite = re.search(r"class (\w+): XCTestCase", text)
    # A whole suite can be named instead of its tests.
    if suite and not re.search(rf"run_ui_tests\.py \w+ \d+ {suite[1]}$", workflow, re.M):
        missing += [f"{suite[1]}/{t}" for t in re.findall(r"func (test\w+)\(", text)
                    if not re.search(rf"{suite[1]}/{t}\b", workflow)]
if missing:
    sys.exit("Not run by board-contrast-qa.yml: " + ", ".join(missing))
print("Every UI test is listed.")
