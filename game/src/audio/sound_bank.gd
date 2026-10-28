class_name SoundBank
extends RefCounted
## Every sound the game can play, with its mixing rules. Sound effects and ambience loops are
## generated with ElevenLabs (sfx/<id>_<n>.ogg, one per variation);
## the music by the generated set (and two synthesised loops from art/audio/music.py).
##
## vol: volume_db. pitch: random pitch spread (+-). cd: cooldown in seconds between two plays of
## the same id. max: voices of this id playing at once. dist: max hearing distance (3D only).
## bus: mixer bus. Positional sounds go through AudioDirector.play_at(), the rest play_2d().

const SFX_DIR := "res://assets/audio/sfx/"

const SOUNDS := {
	# Imps at work
	"dig_earth": {"vol": -9.0, "pitch": 0.08, "cd": 0.05, "max": 4},
	"dig_gold": {"vol": -8.0, "pitch": 0.05, "cd": 0.06, "max": 3},
	"wall_dug": {"vol": -3.0, "pitch": 0.06, "cd": 0.1, "max": 3},
	"claim": {"vol": -11.0, "pitch": 0.04, "cd": 0.15, "max": 2},
	"coins": {"vol": -6.0, "pitch": 0.05, "cd": 0.15, "max": 2},
	"coin": {"vol": -10.0, "pitch": 0.1, "cd": 0.06, "max": 3},
	"step": {"vol": -21.0, "pitch": 0.15, "cd": 0.09, "max": 2, "dist": 30.0},
	"step_heavy": {"vol": -13.0, "pitch": 0.08, "cd": 0.15, "max": 2, "dist": 40.0},
	"step_armor": {"vol": -17.0, "pitch": 0.1, "cd": 0.12, "max": 2, "dist": 35.0},
	"reinforce_tap": {"vol": -9.0, "pitch": 0.1, "cd": 0.06, "max": 3},
	"reinforce_done": {"vol": -5.0, "pitch": 0.05, "cd": 0.15, "max": 2},
	# The hand
	"hand_pickup": {"vol": -5.0, "pitch": 0.06, "cd": 0.05, "max": 2},
	"hand_drop": {"vol": -4.0, "pitch": 0.06, "cd": 0.05, "max": 2},
	"slap": {"vol": -1.0, "pitch": 0.06, "cd": 0.05, "max": 2},
	"summon": {"vol": -5.0, "pitch": 0.05, "cd": 0.1, "max": 2},
	# Rooms and money
	"build": {"vol": -4.0, "pitch": 0.03, "cd": 0.2, "max": 2},
	"sell": {"vol": -4.0, "pitch": 0.02, "cd": 0.4, "max": 1},
	"vending": {"vol": -6.0, "pitch": 0.06, "cd": 0.2, "max": 2},
	"payday": {"vol": -3.0, "pitch": 0.0, "cd": 2.0, "max": 1, "bus": "UI"},
	"payday_unpaid": {"vol": -5.0, "pitch": 0.0, "cd": 2.0, "max": 1, "bus": "UI"},
	"level_up": {"vol": -4.0, "pitch": 0.0, "cd": 1.0, "max": 1, "bus": "UI"},
	# Staff and heroes (babble_<voice>_<mood> phrases are added by _static_init)
	"hurt_imp": {"vol": -8.0, "pitch": 0.06, "cd": 0.1, "max": 2},
	"hurt_hound": {"vol": -7.0, "pitch": 0.06, "cd": 0.1, "max": 2},
	"hurt_succubus": {"vol": -6.0, "pitch": 0.06, "cd": 0.1, "max": 2},
	"hurt_troll": {"vol": -5.0, "pitch": 0.06, "cd": 0.1, "max": 2},
	"hurt_goblin": {"vol": -7.0, "pitch": 0.06, "cd": 0.1, "max": 2},
	"hurt_angel": {"vol": -7.0, "pitch": 0.06, "cd": 0.1, "max": 2},
	"hurt_paladin": {"vol": -6.0, "pitch": 0.06, "cd": 0.1, "max": 2},
	"hurt_cherub": {"vol": -7.0, "pitch": 0.06, "cd": 0.1, "max": 2},
	"audit": {"vol": -10.0, "pitch": 0.05, "cd": 1.0, "max": 1},
	"strike_chant": {"vol": -4.0, "pitch": 0.04, "cd": 1.2, "max": 2},
	"hound_bark": {"vol": -11.0, "pitch": 0.08, "cd": 0.3, "max": 2},
	"hound_growl": {"vol": -12.0, "pitch": 0.06, "cd": 0.8, "max": 1},
	"snore": {"vol": -13.0, "pitch": 0.08, "cd": 0.8, "max": 2, "dist": 35.0},
	"munch": {"vol": -8.0, "pitch": 0.08, "cd": 0.2, "max": 2},
	"punch": {"vol": -4.0, "pitch": 0.08, "cd": 0.08, "max": 3, "dist": 95.0},
	"ko": {"vol": -3.0, "pitch": 0.03, "cd": 0.3, "max": 2},
	"quit": {"vol": -2.0, "pitch": 0.03, "cd": 0.3, "max": 2},
	"portal_spawn": {"vol": -3.0, "pitch": 0.03, "cd": 0.3, "max": 2},
	# Keeper spells
	"smite": {"vol": -2.0, "pitch": 0.05, "cd": 0.2, "max": 2},
	"coffee": {"vol": -5.0, "pitch": 0.03, "cd": 0.5, "max": 1},
	"coffee_sip": {"vol": -10.0, "pitch": 0.08, "cd": 0.3, "max": 2},
	"overtime": {"vol": -5.0, "pitch": 0.02, "cd": 0.5, "max": 1},
	"meeting": {"vol": -5.0, "pitch": 0.0, "cd": 1.0, "max": 1},
	"meeting_over": {"vol": -7.0, "pitch": 0.0, "cd": 1.0, "max": 1},
	"sick_day": {"vol": -6.0, "pitch": 0.03, "cd": 0.3, "max": 2},
	"sick_day_home": {"vol": -7.0, "pitch": 0.05, "cd": 0.3, "max": 2},
	"spell_unlocked": {"vol": -4.0, "pitch": 0.0, "cd": 1.0, "max": 1, "bus": "UI"},
	# Traps and doors
	"blueprint": {"vol": -10.0, "pitch": 0.05, "cd": 0.1, "max": 1},
	"crafted": {"vol": -7.0, "pitch": 0.04, "cd": 0.5, "max": 1},
	"trap_pickup": {"vol": -10.0, "pitch": 0.06, "cd": 0.2, "max": 2},
	"trap_installed": {"vol": -6.0, "pitch": 0.04, "cd": 0.3, "max": 2},
	"trap_red_tape": {"vol": -4.0, "pitch": 0.06, "cd": 0.2, "max": 2},
	"trap_shredder": {"vol": -3.0, "pitch": 0.05, "cd": 0.2, "max": 2},
	"trap_alarm": {"vol": -4.0, "pitch": 0.0, "cd": 1.5, "max": 1},
	"door_hit": {"vol": -5.0, "pitch": 0.08, "cd": 0.15, "max": 2},
	"door_break": {"vol": -2.0, "pitch": 0.04, "cd": 0.3, "max": 2},
	"dismantle": {"vol": -7.0, "pitch": 0.04, "cd": 0.3, "max": 1},
	# Conflict
	"bounty": {"vol": -5.0, "pitch": 0.04, "cd": 0.3, "max": 2},
	"heart_hit": {"vol": -3.0, "pitch": 0.06, "cd": 0.25, "max": 2, "dist": 95.0},
	# Combat hits carry far: a fight is worth hearing from across the dungeon.
	"strike_blade": {"vol": -5.0, "pitch": 0.08, "cd": 0.06, "max": 3, "dist": 95.0},
	"strike_holy": {"vol": -6.0, "pitch": 0.08, "cd": 0.06, "max": 3, "dist": 95.0},
	"strike_claw": {"vol": -5.0, "pitch": 0.08, "cd": 0.06, "max": 3, "dist": 95.0},
	"strike_blunt": {"vol": -4.0, "pitch": 0.08, "cd": 0.06, "max": 3, "dist": 95.0},
	"strike_whip": {"vol": -6.0, "pitch": 0.08, "cd": 0.06, "max": 3, "dist": 95.0},
	"strike_paper": {"vol": -5.0, "pitch": 0.08, "cd": 0.06, "max": 3, "dist": 95.0},
	"death": {"vol": -4.0, "pitch": 0.05, "cd": 0.3, "max": 2, "dist": 90.0},
	"hero_defeated": {"vol": -4.0, "pitch": 0.05, "cd": 0.3, "max": 2, "dist": 90.0},
	"hero_leave": {"vol": -7.0, "pitch": 0.04, "cd": 0.5, "max": 1},
	"enemy_alarm": {"vol": -5.0, "pitch": 0.0, "cd": 20.0, "max": 1, "bus": "UI"},
	# Rescues, headhunting, rallies
	"rescue_pickup": {"vol": -5.0, "pitch": 0.06, "cd": 0.3, "max": 2},
	"rescue_drop": {"vol": -5.0, "pitch": 0.06, "cd": 0.3, "max": 2},
	"headhunt_start": {"vol": -5.0, "pitch": 0.04, "cd": 0.5, "max": 1},
	"headhunted": {"vol": -3.0, "pitch": 0.0, "cd": 1.0, "max": 1, "dist": 95.0},
	"rally": {"vol": -3.0, "pitch": 0.02, "cd": 0.5, "max": 1, "dist": 95.0},
	# The Boss at his desk
	"boss_snore": {"vol": -10.0, "pitch": 0.05, "cd": 3.0, "max": 2, "dist": 50.0},
	"boss_wake": {"vol": -2.0, "pitch": 0.04, "cd": 2.0, "max": 1, "dist": 95.0},
	"boss_hurt": {"vol": -4.0, "pitch": 0.06, "cd": 1.5, "max": 1, "dist": 95.0},
	"boss_defeated": {"vol": -1.0, "pitch": 0.0, "cd": 3.0, "max": 1, "dist": 120.0},
	"phone_ring": {"vol": -7.0, "pitch": 0.03, "cd": 4.0, "max": 1, "dist": 60.0},
	"hero_arrive": {"vol": -6.0, "pitch": 0.04, "cd": 0.4, "max": 2},
	"wave_warning": {"vol": -3.0, "pitch": 0.0, "cd": 3.0, "max": 1, "bus": "UI"},
	"wave": {"vol": -3.0, "pitch": 0.0, "cd": 3.0, "max": 1, "bus": "UI"},
	"wave_cleared": {"vol": -3.0, "pitch": 0.0, "cd": 3.0, "max": 1, "bus": "UI"},
	"raid": {"vol": -4.0, "pitch": 0.0, "cd": 8.0, "max": 1, "bus": "UI"},
	"victory": {"vol": -2.0, "pitch": 0.0, "cd": 5.0, "max": 1, "bus": "UI"},
	"keeper_defeated": {"vol": -3.0, "pitch": 0.0, "cd": 3.0, "max": 1, "bus": "UI"},
	# UI
	"ui_click": {"vol": -9.0, "pitch": 0.05, "cd": 0.03, "max": 2, "bus": "UI"},
	"ui_hover": {"vol": -21.0, "pitch": 0.08, "cd": 0.05, "max": 1, "bus": "UI"},
	"ui_tab": {"vol": -10.0, "pitch": 0.0, "cd": 0.05, "max": 1, "bus": "UI"},
	"ui_error": {"vol": -11.0, "pitch": 0.0, "cd": 0.25, "max": 1, "bus": "UI"},
	"ui_notify": {"vol": -9.0, "pitch": 0.03, "cd": 0.6, "max": 1, "bus": "UI"},
	# STAFF part: new creatures' hurt sounds, projectiles and abilities
	"hurt_vampire": {"vol": -7.0, "pitch": 0.06, "cd": 0.1, "max": 2},
	"hurt_minotaur": {"vol": -5.0, "pitch": 0.06, "cd": 0.1, "max": 2},
	"hurt_gremlin": {"vol": -8.0, "pitch": 0.06, "cd": 0.1, "max": 2},
	"hurt_skeleton": {"vol": -7.0, "pitch": 0.06, "cd": 0.1, "max": 2},
	"hurt_seraph": {"vol": -7.0, "pitch": 0.06, "cd": 0.1, "max": 2},
	"hurt_archangel": {"vol": -5.0, "pitch": 0.06, "cd": 0.1, "max": 2},
	"shot_letter": {"vol": -8.0, "pitch": 0.1, "cd": 0.08, "max": 3, "dist": 80.0},
	"shot_zap": {"vol": -9.0, "pitch": 0.1, "cd": 0.08, "max": 3, "dist": 80.0},
	"shot_beam": {"vol": -7.0, "pitch": 0.06, "cd": 0.1, "max": 2, "dist": 90.0},
	"drain": {"vol": -10.0, "pitch": 0.08, "cd": 0.3, "max": 2},
	"smite_mark": {"vol": -5.0, "pitch": 0.03, "cd": 0.5, "max": 1, "dist": 95.0},
	"hero_heal": {"vol": -6.0, "pitch": 0.04, "cd": 0.5, "max": 1},
	"training": {"vol": -4.0, "pitch": 0.0, "cd": 1.0, "max": 1, "dist": 95.0},
	"micromanage": {"vol": -10.0, "pitch": 0.08, "cd": 0.5, "max": 2},
	"reboot": {"vol": -7.0, "pitch": 0.05, "cd": 0.5, "max": 2},
	"hacked": {"vol": -5.0, "pitch": 0.04, "cd": 0.5, "max": 2},
	"condemned": {"vol": -5.0, "pitch": 0.04, "cd": 0.5, "max": 2},
	"crumble": {"vol": -5.0, "pitch": 0.06, "cd": 0.3, "max": 2},
	"lawsuit": {"vol": -8.0, "pitch": 0.03, "cd": 2.0, "max": 1},
	# Menus, save and load (MENUS)
	"ui_stamp": {"vol": -6.0, "pitch": 0.04, "cd": 0.3, "max": 1, "bus": "UI"},
	"ui_whoosh": {"vol": -12.0, "pitch": 0.08, "cd": 0.12, "max": 1, "bus": "UI"},
	"ui_punch_clock": {"vol": -6.0, "pitch": 0.0, "cd": 0.5, "max": 1, "bus": "UI"},
	"ui_drawer": {"vol": -8.0, "pitch": 0.04, "cd": 0.3, "max": 1, "bus": "UI"},
	"ui_speed": {"vol": -12.0, "pitch": 0.0, "cd": 0.15, "max": 1, "bus": "UI"},
	# The career map's elevator (TowerView plays these itself).
	"elevator_ding": {"vol": -7.0, "pitch": 0.0, "cd": 0.2, "max": 1, "bus": "UI"},
	"elevator_gate": {"vol": -9.0, "pitch": 0.06, "cd": 0.15, "max": 2, "bus": "UI"},
	"elevator_hum": {"vol": -13.0, "pitch": 0.0, "cd": 0.2, "max": 1, "bus": "UI"},
	"elevator_click": {"vol": -8.0, "pitch": 0.05, "cd": 0.05, "max": 2, "bus": "UI"},
	# HELLOS: the fax machine (bad-news memos), the sign-in chime, the coffee break's lock screen.
	"ui_fax": {"vol": -12.0, "pitch": 0.03, "cd": 20.0, "max": 1, "bus": "UI"},
	"ui_signin": {"vol": -10.0, "pitch": 0.0, "cd": 2.0, "max": 1, "bus": "UI"},
	"ui_lock": {"vol": -10.0, "pitch": 0.0, "cd": 0.3, "max": 1, "bus": "UI"},
	"ui_unlock": {"vol": -10.0, "pitch": 0.0, "cd": 0.3, "max": 1, "bus": "UI"},
	# HEAT part: the lift strains and creaks the deeper it goes (TowerView mixes these in).
	"elevator_hum_hot": {"vol": -12.0, "pitch": 0.0, "cd": 0.2, "max": 1, "bus": "UI"},
	"elevator_creak_hot": {"vol": -10.0, "pitch": 0.08, "cd": 0.4, "max": 2, "bus": "UI"},
	# --- Explore: points of interest (PoiView) and corporate events ---
	"poi_found": {"vol": -4.0, "pitch": 0.0, "cd": 1.5, "max": 1, "bus": "UI"},
	"crate_open": {"vol": -3.0, "pitch": 0.04, "cd": 0.5, "max": 1, "dist": 90.0},
	"mimic_bite": {"vol": -2.0, "pitch": 0.04, "cd": 0.5, "max": 1, "dist": 90.0},
	"gem_hit": {"vol": -9.0, "pitch": 0.1, "cd": 0.08, "max": 3},
	"vent_whoosh": {"vol": -4.0, "pitch": 0.04, "cd": 1.0, "max": 1, "dist": 90.0},
	"holy_wake": {"vol": -3.0, "pitch": 0.02, "cd": 2.0, "max": 1, "dist": 110.0},
	"walk_in": {"vol": -4.0, "pitch": 0.03, "cd": 0.8, "max": 1, "dist": 90.0},
	"corp_memo": {"vol": -4.0, "pitch": 0.0, "cd": 2.0, "max": 1, "bus": "UI"},
	"fire_alarm": {"vol": -7.0, "pitch": 0.0, "cd": 3.0, "max": 1, "bus": "UI"},
	"party_horn": {"vol": -6.0, "pitch": 0.05, "cd": 2.0, "max": 1, "bus": "UI"},
	"power_down": {"vol": -5.0, "pitch": 0.0, "cd": 3.0, "max": 1, "bus": "UI"},
	"cash_register": {"vol": -6.0, "pitch": 0.03, "cd": 2.0, "max": 1, "bus": "UI"},
	"bus_horn": {"vol": -6.0, "pitch": 0.0, "cd": 3.0, "max": 1, "bus": "UI"},
	# Rooms part: HR Office, Shredding & Recycling, Conference Room, Server Room.
	"recycle": {"vol": -4.0, "pitch": 0.06, "cd": 0.3, "max": 2},
	"server_fire": {"vol": -3.0, "pitch": 0.04, "cd": 0.5, "max": 2, "dist": 60.0},
	"extinguish": {"vol": -5.0, "pitch": 0.06, "cd": 0.3, "max": 2},
	"meltdown": {"vol": -2.0, "pitch": 0.03, "cd": 1.0, "max": 1, "dist": 70.0},
	"hr_stamp": {"vol": -8.0, "pitch": 0.08, "cd": 0.25, "max": 2},
	# COMBAT: weight-class impacts layered under the strike sounds (COMBAT_HITS), wind-ups, knock-out
	# bells, drops onto enemies, the battle spells and a rival keeper's phone call.
	"hit_light": {"vol": -9.0, "pitch": 0.1, "cd": 0.06, "max": 3, "dist": 80.0},
	"hit_medium": {"vol": -7.0, "pitch": 0.08, "cd": 0.06, "max": 3, "dist": 90.0},
	"hit_heavy": {"vol": -4.0, "pitch": 0.06, "cd": 0.1, "max": 2, "dist": 100.0},
	"windup_heavy": {"vol": -10.0, "pitch": 0.08, "cd": 0.2, "max": 2, "dist": 70.0},
	"swing_whoosh": {"vol": -14.0, "pitch": 0.12, "cd": 0.08, "max": 2, "dist": 50.0},
	"ko_bell": {"vol": -8.0, "pitch": 0.03, "cd": 2.0, "max": 1},
	"drop_slam": {"vol": -3.0, "pitch": 0.06, "cd": 0.2, "max": 2},
	"spell_team_building": {"vol": -5.0, "pitch": 0.03, "cd": 0.5, "max": 1},
	"spell_mandatory_fun": {"vol": -5.0, "pitch": 0.03, "cd": 0.5, "max": 1},
	"spell_retreat": {"vol": -5.0, "pitch": 0.03, "cd": 0.5, "max": 1},
	"rival_call": {"vol": -8.0, "pitch": 0.0, "cd": 3.0, "max": 1, "bus": "UI"},
}
## COMBAT: the impact layered under a strike, per attacker weight class (Defs.weight).
const COMBAT_HITS := ["hit_light", "hit_medium", "hit_heavy"]
## Rooms part: a loop that hovers at the nearest tile of each of these rooms (only during
## meetings for the Conference Room). room -> [path, volume dB]
const ROOM_LOOPS := {
	Defs.Room.RECYCLING: ["res://assets/audio/ambience/amb_shredder.ogg", -9.0],
	Defs.Room.SERVER: ["res://assets/audio/ambience/amb_server.ogg", -8.0],
	Defs.Room.CONFERENCE: ["res://assets/audio/ambience/amb_conference.ogg", -8.0],
	Defs.Room.HR_OFFICE: ["res://assets/audio/ambience/amb_hr.ogg", -10.0],
}

## Voice and hurt sound suffix per creature kind.
const VOICE_OF := {
	Defs.Creature.IMP: "imp",
	Defs.Creature.HELLHOUND: "hound",
	Defs.Creature.SUCCUBUS: "succubus",
	Defs.Creature.TROLL: "troll",
	Defs.Creature.GOBLIN: "goblin",
	Defs.Creature.ANGEL: "angel",
	Defs.Creature.PALADIN: "paladin",
	Defs.Creature.CHERUB: "cherub",
	Defs.Creature.VAMPIRE: "vampire", Defs.Creature.MINOTAUR: "minotaur", Defs.Creature.GREMLIN: "gremlin",
	Defs.Creature.SKELETON: "skeleton", Defs.Creature.SERAPH: "seraph", Defs.Creature.ARCHANGEL: "archangel",
}
## Babble loudness per voice (the phrases are levelled when generated).
const BABBLE_VOL := {"imp": -10.0, "succubus": -9.0, "troll": -7.0, "goblin": -9.0, "angel": -8.0,
	"paladin": -7.0, "cherub": -9.0,
	"vampire": -8.0, "minotaur": -7.0, "gremlin": -9.0, "skeleton": -9.0, "seraph": -9.0, "archangel": -6.0}

static var sounds := {}  # SOUNDS plus the generated babble entries


static func _static_init() -> void:
	sounds = SOUNDS.duplicate()
	for v in BABBLE_VOL:
		for mood in ["chat", "grumble", "happy"]:
			sounds["babble_%s_%s" % [v, mood]] = {"vol": BABBLE_VOL[v], "pitch": 0.04, "cd": 0.25, "max": 3}

## The calm playlist, in order (the AudioDirector rotates it, crossfading between tracks).
const MUSIC := ["res://assets/audio/music/lounge.ogg", "res://assets/audio/music/hold_music.ogg",
	"res://assets/audio/music/office_hours.ogg", "res://assets/audio/music/quarterly.ogg",
	"res://assets/audio/music/overtime.ogg"]
## Fights, raids and audits that involve you crossfade to this loop.
const MUSIC_BATTLE := "res://assets/audio/music/battle.ogg"
const MUSIC_VICTORY := "res://assets/audio/music/victory.ogg"
const MUSIC_DEFEAT := "res://assets/audio/music/defeat.ogg"
const AMB_DUNGEON := "res://assets/audio/ambience/amb_dungeon.ogg"
const AMB_LAVA := "res://assets/audio/ambience/amb_lava.ogg"
## The Boss's corner office: a ticking clock and a faint hum at every Heart tile.
const AMB_OFFICE := "res://assets/audio/ambience/amb_office.ogg"
## The combat hit sound per attacker kind (FX strike).
const STRIKE_OF := {
	Defs.Creature.IMP: "strike_claw",
	Defs.Creature.HELLHOUND: "strike_claw",
	Defs.Creature.SUCCUBUS: "strike_whip",
	Defs.Creature.TROLL: "strike_blunt",
	Defs.Creature.GOBLIN: "strike_paper",
	Defs.Creature.ANGEL: "strike_holy",
	Defs.Creature.PALADIN: "strike_blade",
	Defs.Creature.CHERUB: "strike_holy",
	Defs.Creature.VAMPIRE: "strike_paper", Defs.Creature.MINOTAUR: "strike_blunt", Defs.Creature.GREMLIN: "shot_zap",
	Defs.Creature.SKELETON: "punch", Defs.Creature.SERAPH: "strike_holy", Defs.Creature.ARCHANGEL: "strike_blade",
}

var _variants := {}  # id -> Array[AudioStream]


static func def(id: String) -> Dictionary:
	return sounds.get(id, {})


## All variations of a sound (loaded on first use). Empty if the files are missing.
func variants(id: String) -> Array:
	if _variants.has(id):
		return _variants[id]
	var out: Array = []
	var n := 1
	while true:
		var path := "%s%s_%d.ogg" % [SFX_DIR, id, n]
		if not ResourceLoader.exists(path):
			path = path.get_basename() + ".wav"
		if not ResourceLoader.exists(path):
			break
		var s: AudioStream = load(path)
		if s:
			out.append(s)
		n += 1
	_variants[id] = out
	return out


static func load_loop(path: String, loop: bool = true) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var s: AudioStream = load(path)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = loop
	return s
