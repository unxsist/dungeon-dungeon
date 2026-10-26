# Audio by ElevenLabs, and a narrator from Head Office

Every sound effect in Hell, Inc. is now generated with ElevenLabs instead of synthesised:
220 takes of 92 sounds, plus new dungeon and lava loops. Spells, traps, doors, hero waves,
raids, victory and defeat each have their own sound now; until today they borrowed (re-pitched)
digging and payday sounds. Creatures chatter in whole gibberish phrases (chat, grumble, happy)
instead of beeped syllables, and the three hero types got voices and pain yelps of their own.

There is also a narrator, in the style of Dungeon Keeper's mentor but working for Hell's
head office: 48 lines covering 32 situations ("Your Heart is under attack!", "Payday. Everyone has
been paid. Try not to make a habit of it.", "A strike. How... unionised."). The voice is not final.

Music and the heartbeat are still the synthesised ones.

## What's new

### Sound effects

![The first take of every sound effect](2026-10-26-elevenlabs/02_sfx_sheet.jpg)
*The first take of each effect: waveform, spectrogram and level. Short hits start right on the
onset (silence before it is cut), and every take is levelled to its own loudness target.*

- **All 64 effects re-made**, most with 2–5 takes so repeats don't sound identical: digging,
  gold, rubble, claiming, coins, footsteps, bricks, the hand, slaps, summoning, building, selling,
  the vending machine, payday fanfare and sad trombone, level-up, snores, munching, punches,
  knock-outs (with little birds), quitting (with a door slam), portals, the Goblin's audit, and
  paper-and-office UI clicks.
- **New dedicated sounds** for things that used to borrow others:
  - **Spells:** Performance Review (a giant rubber stamp and a thunderclap), Coffee Break,
    Overtime (a ticking clock into a factory whistle), Call a Meeting (a hand bell) and adjourning
    it, Sick Day.
  - **Traps and doors:** Red Tape (a screeching tape dispenser), the Shredder, the Alarm Bell,
    door hits, a door smashed apart, crafting, blueprints, crates and installing.
  - **Conflict:** the Heart being hit, soul bounties, heroes arriving (a harp and choir), the wave
    warning (heavenly trumpets), the Pearly Gates opening, wave cleared, raids (a war horn), victory,
    and a keeper's defeat.
- **Ambience:** a new dungeon loop (drips, rumble, wind, far-off creaks) and lava loop (thick blorps,
  sizzle), both generated as seamless loops.

### Creature voices

![Babble phrases and pain yelps](2026-10-26-elevenlabs/03_voices_sheet.jpg)
*Gibberish phrases (chat, grumble, happy) and pain yelps for every speaking creature.*

- **Imp, Succubus, Troll, Goblin, Angel, Paladin and Cherub** each have their own voice: the imp
  squeaks, the troll is slow and dopey, the goblin is nasal and nervous, the paladin booms from
  inside his helmet. Each has 3 takes per mood plus 3 pain yelps. Hellhounds bark, growl and whimper.
- Complaints, strikes and new arrivals play a whole phrase now, slightly faster or slower depending
  on how much the creature has to say.

### The narrator

- **What it reads:** sim notices now carry a narrator key (`say`) to the client, alongside the
  text. A `Narrator` node reads them out one line at a time.
- **No spam:** each line has its own cooldown, from 10 s for "not enough gold" to 2 min for "your
  staff are unhappy", and lines that wait in the queue for over 6 s are dropped.
- **Urgent lines go first:** Heart attacks, raids, waves, victory and defeat jump the queue and cut
  off chattier lines.
- **When it plays:** only in real matches, not on the main menu. The welcome line plays at the
  start of a match.

![The in-game mix, recorded](2026-10-26-elevenlabs/04_ingame_mix.jpg)
*25 s of the real master mix during `--scenario=invasion` (`--record-audio`): the welcome and
wave lines over the ducked game sounds, then the battle. It peaks at -3.3 dBFS with no clipping.*

## Under the hood

- **Game side:**
  - **`SoundBank`** loads `.ogg` takes (with `.wav` as a fallback) and registers the babble ids.
  - **`AudioDirector.MAPPED_FX`/`GLOBAL_FX`** now point at the dedicated sounds. Trap fire picks
    the sound by trap kind, and raids play for both the raider and the raided.
  - **`Narrator`** (`src/audio/narrator.gd`) is created by `main.gd` for matches.
  - **Notices:** `Simulation.notice(f, text, key, say)` takes the narrator key, `Host` forwards it,
    and `Client.announce(key)` emits it.
- **Mixer:** a new `Voice` bus. Music and Ambience have a compressor keyed on it, which ducks them
  by about 8 dB while the narrator speaks.
- **Synth scripts:** `art/audio/sfx.py` now renders to `art/work/synth_sfx/` for reference only, so
  `build.py` no longer overwrites the generated sounds. The old syllable voice files are deleted.

## Tests

- `run_tests.gd`: **434 checks, all passed**, including new checks that payday notices carry the
  `payday_paid` / `payday_unpaid` narrator keys.
- `audio_smoke.gd`: **passed**, with new checks:
  - every FX mapping, trap and creature voice has sound files;
  - every narrator key has takes;
  - the Voice bus exists;
  - urgent lines are spoken first, and a key doesn't repeat within its cooldown.
- `view_smoke.gd` and `ui_smoke.gd`: **passed**.

## Known gaps

- **Not heard yet:** the sounds were judged only by waveforms, spectrograms and levels. Some takes will be off (a "poof" that is mostly hiss, birds that are too quiet).
- **Slow delivery:** the overlord delivers lines slowly (the welcome is 11 s, the defeat 9 s). The
  CEO and assistant candidates are about 30% quicker.
- **Not narrated:** level-ups and brawls (too frequent), and refusals like "rooms go on your own
  floor".
- **Music:** still the synthesised loops.
