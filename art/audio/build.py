"""Rebuild the synthesised audio (music, heartbeat) and the review sheets.

  python3 art/audio/build.py            # heartbeat + music, then preview sheets of everything
  python3 art/audio/build.py --no-music # skip the (slow, ~1 min) music render

Sound effects, the dungeon and lava loops and the narrator come from ElevenLabs instead
(the generated set and narrator.py); this script only draws their review sheets.

Then run `godot --headless --import` in game/. Review sheets (waveform, spectrogram, loop seam,
see analyze.py) go to art/audio/preview/*.jpg.
"""

import glob
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
AUDIO = os.path.join(ROOT, "game", "assets", "audio")
PREVIEW = os.path.join(HERE, "preview")


def run(*args):
	print("$", " ".join(args))
	subprocess.run([sys.executable, *args], check=True, cwd=ROOT)


def sheet(name, files):
	png = os.path.join(PREVIEW, name + ".png")
	run(os.path.join(HERE, "analyze.py"), "--sheet", png, *files)
	subprocess.run(["magick", png, "-resize", "1400x>", "-quality", "82", png[:-4] + ".jpg"], check=True)
	os.remove(png)


def main(argv):
	run(os.path.join(HERE, "ambience.py"), "--only", "heartbeat")
	if "--no-music" not in argv:
		run(os.path.join(HERE, "music.py"))
	os.makedirs(PREVIEW, exist_ok=True)
	sfx = sorted(glob.glob(os.path.join(AUDIO, "sfx", "*_1.ogg")))
	voices = [f for f in sfx if os.path.basename(f).startswith(("babble_", "hurt_"))]
	sheet("sfx", [f for f in sfx if f not in voices])
	sheet("voices", voices)
	sheet("loops", sorted(glob.glob(os.path.join(AUDIO, "ambience", "*.ogg")) + glob.glob(os.path.join(AUDIO, "music", "*.ogg"))))


if __name__ == "__main__":
	main(sys.argv[1:])
