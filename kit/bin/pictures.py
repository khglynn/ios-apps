"""The pictures a check took, by the names it gave them: pictures.py <what xcresulttool exported> <folder>. For simulator."""
import json
import pathlib
import re
import shutil
import sys

made, out = map(pathlib.Path, sys.argv[1:])
for test in json.loads((made / "manifest.json").read_text()):
    for one in test["attachments"]:
        # "4 locked_0_1B2C….png" is "4 locked.png"
        name = re.sub(r"_\d+_[0-9A-Fa-f-]{36}(?=\.)", "", one["suggestedHumanReadableName"])
        # A failed test adds notes named after what it looked for, quotes and all, and GitHub refuses the whole download for one.
        name = re.sub(r'[":<>|*?\r\n/\\]', "", name)
        shutil.copy(made / one["exportedFileName"], out / name)
