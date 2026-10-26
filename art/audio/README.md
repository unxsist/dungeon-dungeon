# Procedural audio

Every sound in Hell, Inc. is synthesised here. No samples, no downloads. Python 3 stdlib only
(ffmpeg encodes the Ogg loops, ImageMagick builds the review sheets).

```sh
python3 art/audio/build.py              # everything (~75 s) + review sheets in preview/
python3 art/audio/sfx.py --only slap    # one recipe; --list shows them all
python3 art/audio/music.py --stems      # also writes per-instrument stems to art/work/
python3 art/audio/analyze.py --sheet /tmp/s.png game/assets/audio/sfx/slap_*.wav
cd game && godot --headless --import    # after regenerating
```

| File | What |
|---|---|
| `synth.py` | the toolkit: band-limited oscillators, noise, envelopes, filters (one-pole, biquad, TPT SVF, vowel formants), Karplus-Strong pluck, bells, FM, cartoon voice, echo, Freeverb, chorus, mixing, WAV/Ogg output, seamless loop folding |
| `sfx.py` | one recipe per sound, several variations each -> `game/assets/audio/sfx/<id>_<n>.wav` (22 kHz mono, -3 dBFS peaks) |
| `ambience.py` | seamless loops: dungeon drone (stereo), lava bubbling and heartbeat (mono, positional) |
| `music.py` | two arranged loops at 32 kHz stereo: *Please Hold* (swing lounge, D minor, 76.8 s) and *Mandatory Overtime* (creepy waltz, A minor, 62.6 s) |
| `analyze.py` | stats (peak, RMS, HF share, clipping, loop seam) and waveform/spectrogram/seam plots |

How to check a sound without ears: look at its plot. Envelopes should start and end at
zero, nothing should touch the orange -1 dBFS line, the spectrogram should stay mostly
below 6 kHz, and for loops the yellow seam strip (last 20 ms | first 20 ms) must be continuous.
Loops are rendered past their end and the overhang is folded back onto the start; stateful
filters run over two periods (`synth.loop_filter`). `--record-audio=PATH` in the game records
the real master mix for the same treatment.

Relative in-game loudness, cooldowns and voice limits live in `game/src/audio/sound_bank.gd`.
