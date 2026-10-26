# Audio

The released builds use sounds, voices and music made with ElevenLabs. Those files are not in this repository: the terms
allow them inside a finished game, not as loose files.

What is here is the game's own synthesiser, in plain Python 3 (ffmpeg encodes, ImageMagick builds review sheets). Two of the
calm music loops still come from it: *Please Hold* and *Mandatory Overtime*.

```sh
python3 art/audio/build.py              # synth music + review sheets in preview/
python3 art/audio/music.py --stems      # also writes per-instrument stems to art/work/
python3 art/audio/analyze.py --sheet /tmp/s.png game/assets/audio/music/overtime.ogg
```

| File | What |
|---|---|
| `synth.py` | the toolkit: band-limited oscillators, noise, envelopes, filters, plucked strings, bells, FM, cartoon voice, echo, reverb, chorus, mixing, WAV/Ogg output, seamless loop folding |
| `sfx.py` | the old synth recipes for sound effects (reference only, -> `art/work/synth_sfx/`) |
| `ambience.py` | seamless loops: heartbeat, dungeon drone and lava |
| `music.py` | two arranged loops at 32 kHz stereo: *Please Hold* (swing lounge, D minor, 76.8 s) and *Mandatory Overtime* (creepy waltz, A minor, 62.6 s) |
| `analyze.py` | stats (peak, RMS, HF share, clipping, loop seam) and waveform/spectrogram/seam plots |

How to check a sound without ears: look at its plot. Envelopes should start and end at zero, nothing should touch the orange
-1 dBFS line, the spectrogram should stay mostly below 6 kHz, and for loops the yellow seam strip must be continuous.
