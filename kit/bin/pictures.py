"""The pictures a check took, by the names it gave them, and what Xcode kept of a failure: pictures.py <what xcresulttool exported>
<folder>. For simulator."""
import json
import pathlib
import re
import shutil
import subprocess
import sys

made, out = map(pathlib.Path, sys.argv[1:])
for test in json.loads((made / "manifest.json").read_text()):
    for one in test["attachments"]:
        if one["exportedFileName"].endswith(".mp4"): continue        # Xcode films a failure, and two of Lift's were 700 MB
        # "4 locked_0_1B2C….png" is "4 locked.png"
        name = re.sub(r"_\d+_[0-9A-Fa-f-]{36}(?=\.)", "", one["suggestedHumanReadableName"])
        # Xcode names some after what it couldn't find, quotes and all, and GitHub refuses the whole download over one of those.
        name = re.sub(r'[^\w .,()+-]', "", name)
        shutil.copy(made / one["exportedFileName"], out / name)
        # As JPEG: a run's download was past 40 MB, more than an agent on another of Kevin's machines can be handed.
        if name.endswith(".png") and subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "90", str(out / name), "--out", str(out / name[:-4]) + ".jpg"], stdout=subprocess.DEVNULL).returncode == 0:
            (out / name).unlink()
