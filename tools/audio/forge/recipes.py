"""Recipes for every forged cue (#925): which CC0 recordings, how they are layered and pushed.

A recipe is f(v, r) -> signal, where v is the take number (0, 1, 2...) and r a seeded RNG.
Takes of one cue use different source recordings, so repeats do not machine-gun.
"""
import numpy as np

from dsp import (SR, airhorn, bp, burst, comp, cut, decay, drive, fade, gain, high_shelf, hp,
		limit, load, low_shelf, lp, mix, noise, norm, peq, pitch, rattle, secs, sine_drop, squeak)

# --- Source shortcuts (paths inside the pinned free-sfx-library checkout) ---
LAV = "sounds/lavender-cc0-sounds/"


def kenney(name, i):
	"""Kenney Impact Sounds (CC0), e.g. kenney('impactPunch_heavy', 2)."""
	return load(LAV + "kenney_impactsounds/Audio/%s_%03d.ogg" % (name, i % 5))


def bfh(name):
	"""75 CC0 breaking / falling / hit SFX (rubberduck, CC0)."""
	return load(LAV + "75-cc0-breaking-falling-hit-sfx/bfh1_%s.ogg" % name)


def warfork(name, voice="male"):
	"""Warfork player voice efforts (CC0): grunts and pain breaths, no words."""
	return load(LAV + "warfork-cc0/sounds/players/%s/%s.ogg" % (voice, name))


def kit(path):
	"""Wyzowl sfx-kit (CC0)."""
	return load("sounds/sfx-kit/" + path + ".wav")


def woosh(name):
	"""Ben Burnes, Micro Pack - Organic Wooshes (CC0, recorded)."""
	return load(LAV + "Micro Pack - Organic Wooshes/" + name + ".wav")


def drum(path):
	"""Karoryfer Samples drums from the Stargate sample pack (CC0, recorded)."""
	return load("sounds/stargate-sample-pack/karoryfer/" + path + ".wav")


def pick(seq, v):
	return seq[v % len(seq)]


CUES = {}

# Mix: how loud each cue should land in game (loudest 400 ms, LUFS, after the cue's
# volume_db; build.py sets volume_db from it). Contact is the loudest thing on the field,
# moves are clearly heard, feet sit underneath. First guesses for Tim's ears.
MIX = {
	"big_hit_monster": -10.5, "big_hit": -14.0, "tackle": -17.0, "tackle_light": -21.0,
	"block_hit": -25.0, "hit_thud": -20.0, "truck": -15.0, "stiff_arm": -19.0, "wall_hit": -16.0,
	"ankle_break": -16.0, "move_beat": -22.0, "juke": -24.0, "spin": -24.0, "hurdle": -24.0,
	"dive": -22.0, "jump": -28.0, "stumble": -25.0, "tackle_whiff": -24.0,
	"snap": -24.0, "throw": -25.0, "catch": -22.0, "swat": -21.0, "fumble": -21.0,
	"incomplete": -25.0, "lateral": -25.0,
	"footstep_turf": -36.0, "land_turf": -27.0, "wall_touch": -28.0, "wall_jump": -23.0,
	"fence_bounce": -23.0,
	"score_sting": -14.0, "yeet_cash_in": -15.0, "yeet_mode_loop": -27.0,
}
# Cues that fire often: tests keep their volume_db at -8 dB or lower.
FREQUENT = {"fumble", "incomplete", "lateral", "block_hit", "move_beat", "juke", "spin", "dive",
		"hurdle", "wall_jump", "fence_bounce", "stumble", "tackle_whiff"}


def punch(x, thr=-20.0, ratio=4.0, drv=6.0, lim=-6.0, air=2.0):
	"""The shared finish for contact sounds: compress (slow attack keeps the crack),
	saturate, add a little air, then limit so the hit is dense and loud for its peak."""
	x = hp(x, 35.0, 1)
	x = comp(x, thr, ratio, 8.0, 100.0)
	x = drive(x, drv)
	x = high_shelf(x, 5000, air)
	return limit(x, lim, 50.0)


def cue(name, takes=3, peak=-6.5, max_len=None, floor=-45.0):
	def wrap(fn):
		CUES[name] = dict(fn=fn, takes=takes, peak=peak, max_len=max_len, floor=floor)
		return fn
	return wrap


# ---------------------------------------------------------------- hits
# Layer plan per tier (game-feel: the sound starts on contact, bigger tier = deeper,
# longer and crunchier, not just louder):
#   smack  - a real punch recording, the bright "crack" of pads meeting
#   body   - a soft heavy impact (bodies, bags), the weight
#   crunch - a short high-passed breaking/hit recording, gear and plastic
#   sub    - a falling sine under HEAVY and MONSTER, the boom
#   grunt  - a short effort breath under SOLID and up

def _smack(v, name="impactPunch_heavy", semis=0.0, hp_hz=110, tau=0.09):
	x = pitch(kenney(name, v), semis)
	x = hp(x, hp_hz)
	x = peq(x, 2600, 5, 0.9)
	return decay(x, 0.02, tau)


def _body(v, name="impactSoft_heavy", semis=0.0, tau=0.16):
	x = pitch(kenney(name, v), semis)
	x = lp(x, 900, 1)
	return decay(low_shelf(x, 120, 4), 0.03, tau)


def _crunch(name, hp_hz=1400, tau=0.05, semis=0.0):
	x = pitch(bfh(name), semis)
	return decay(hp(x, hp_hz), 0.01, tau)


@cue("tackle_light", max_len=0.4)
def tackle_light(v, r):
	x = mix(
		(_smack(v, "impactPunch_medium", 1.5, 160, 0.05), 0.0, 0.0),
		(_body(v, "impactSoft_medium", 1.0, 0.06), 0.0, -4.0),
		(decay(hp(kit("foley/foley-fabric-touch"), 400), 0.02, 0.05), 0.005, -9.0),
	)
	return punch(x, -18, 3, 4, -5)


@cue("block_hit", max_len=0.3)
def block_hit(v, r):
	x = mix(
		(_smack(v + 2, "impactPunch_medium", 0.0, 140, 0.04), 0.0, -2.0),
		(_body(v + 1, "impactSoft_medium", -1.0, 0.05), 0.0, 0.0),
		(decay(hp(kit("foley/foley-plastic-touch"), 600), 0.01, 0.03), 0.004, -8.0),
	)
	return punch(x, -18, 3, 3, -4)


@cue("tackle", max_len=0.65)
def tackle(v, r):
	grunt = pick([warfork("pain50"), warfork("pain75"), warfork("dash_1")], v)
	x = mix(
		(_smack(v, "impactPunch_heavy", 0.0, 100, 0.08), 0.0, 0.0),
		(_body(v, "impactSoft_heavy", 0.0, 0.14), 0.0, -1.0),
		(_crunch(pick(["hit_04", "hit_08", "hit_13"], v), 1600, 0.04), 0.004, -10.0),
		(sine_drop(110, 52, 0.3, 0.03, 0.06), 0.0, -9.0),
		(decay(hp(cut(grunt, 0.3), 200), 0.12, 0.08), 0.03, -14.0),
	)
	return punch(x, -20, 4, 6, -7)


@cue("big_hit", max_len=0.95)
def big_hit(v, r):
	grunt = pick([warfork("pain75"), warfork("pain100"), warfork("pain50", "padpork")], v)
	x = mix(
		(_smack(v + 1, "impactPunch_heavy", -1.0, 90, 0.11), 0.0, 0.0),
		(_body(v + 2, "impactSoft_heavy", -1.5, 0.22), 0.0, 0.0),
		(decay(lp(kit("impacts/impact-deep-hard"), 500), 0.04, 0.09), 0.0, -4.0),
		(_crunch(pick(["breaking_02", "hit_06", "hit_12"], v), 1300, 0.07), 0.003, -7.0),
		(_crunch(pick(["hit_09", "hit_10", "hit_05"], v), 2500, 0.03), 0.012, -11.0),
		(sine_drop(100, 42, 0.5, 0.035, 0.1), 0.0, -4.0),
		(decay(hp(cut(grunt, 0.4), 180), 0.15, 0.1), 0.035, -11.0),
	)
	return decay(punch(x, -22, 5, 9, -8), 0.14, 0.14)


@cue("big_hit_monster", max_len=1.5, floor=-50.0)
def big_hit_monster(v, r):
	grunt = pick([warfork("pain100"), warfork("death"), warfork("pain100", "padpork")], v)
	x = mix(
		(_smack(v + 3, "impactPunch_heavy", -2.5, 80, 0.14), 0.0, 0.0),
		(_smack(v + 1, "impactPunch_heavy", 1.0, 300, 0.06), 0.006, -6.0),
		(_body(v, "impactSoft_heavy", -3.0, 0.3), 0.0, 0.0),
		(decay(lp(kit("cinematic-hits/cinematic-slam-big"), 2500), 0.08, 0.22), 0.0, 3.0),
		(decay(lp(kit("booms-and-bass/boom-hit-strong"), 300), 0.06, 0.2), 0.0, 4.0),
		(_crunch(pick(["breaking_01", "breaking_02", "rock_breaking_02"], v), 1100, 0.12, -2.0), 0.004, -5.0),
		(_crunch(pick(["hit_01", "hit_03", "hit_11"], v), 2200, 0.04), 0.015, -9.0),
		(rattle(0.5, 900, 2500, 9000, 0.12, r), 0.02, -16.0),
		(sine_drop(85, 32, 1.0, 0.05, 0.18), 0.0, -2.0),
		(decay(hp(cut(grunt, 0.55), 160), 0.2, 0.12), 0.05, -9.0),
	)
	return decay(punch(x, -24, 6, 12, -9), 0.3, 0.3)


@cue("hit_thud", takes=1, max_len=0.9)
def hit_thud(v, r):
	x = mix(
		(sine_drop(75, 32, 0.7, 0.04, 0.13, 0.001), 0.0, 0.0),
		(decay(lp(kit("impacts/impact-deep-hard"), 160), 0.05, 0.12), 0.0, -2.0),
	)
	return lp(drive(x, 8), 240)


@cue("truck", max_len=0.9)
def truck(v, r):
	"""Lowering the shoulder and running a man over: a shove, a big body hit, a grunt."""
	grunt = pick([warfork("dash_1"), warfork("jump_2"), warfork("dash_2")], v)
	x = mix(
		(lp(woosh(pick(["Thunk 1", "Thunk 2", "Classic Swish 1"], v)), 3000), 0.0, -8.0),
		(_smack(v + 4, "impactPunch_heavy", -2.0, 90, 0.1), 0.06, 0.0),
		(_body(v + 3, "impactSoft_heavy", -2.0, 0.2), 0.06, 0.0),
		(_crunch(pick(["hit_07", "hit_04", "hit_08"], v), 1500, 0.05), 0.064, -9.0),
		(sine_drop(95, 40, 0.45, 0.035, 0.09), 0.06, -5.0),
		(decay(hp(cut(grunt, 0.35), 200), 0.12, 0.08), 0.0, -8.0),
	)
	return punch(x, -22, 5, 9, -8)


@cue("stiff_arm", max_len=0.5)
def stiff_arm(v, r):
	"""An arm whips out and a palm smacks the shoulder pad."""
	x = mix(
		(hp(kit(pick(["swishes-and-zips/swish-hard", "swishes-and-zips/swish-medium", "whooshes/whoosh-fast-hard"], v)), 600), 0.0, -4.0),
		(_smack(v + 2, "impactPunch_medium", 2.0, 220, 0.05), 0.09, 0.0),
		(_body(v + 4, "impactSoft_medium", 0.0, 0.06), 0.09, -5.0),
		(decay(hp(cut(warfork(pick(["jump_1", "jump_2", "wj_1"], v)), 0.25), 250), 0.08, 0.06), 0.07, -12.0),
	)
	return punch(x, -20, 4, 6, -6)


@cue("wall_hit", max_len=0.9)
def wall_hit(v, r):
	"""A body slams concrete, then the chain-link shakes: dull thud plus noisy rattle, no ring."""
	x = mix(
		(_body(v, "impactSoft_heavy", -2.0, 0.18), 0.0, 0.0),
		(lp(pitch(kenney("footstep_concrete", v + 1), -7), 2500), 0.0, -3.0),
		(decay(lp(kit("impacts/impact-deep-hard"), 400), 0.03, 0.08), 0.0, -5.0),
		(_smack(v, "impactPunch_heavy", -3.0, 120, 0.06), 0.0, -6.0),
		(rattle(0.6, 2200, 1800, 9000, 0.18, r), 0.03, -9.0),
		(rattle(0.5, 700, 600, 3000, 0.12, r), 0.035, -14.0),
		(decay(hp(drum("percussion/chain_drop"), 1500), 0.08, 0.15), 0.03, -15.0),
		(sine_drop(75, 38, 0.4, 0.03, 0.07), 0.0, -8.0),
	)
	return punch(x, -20, 4, 6, -7, 0.0)


# ---------------------------------------------------------------- feet and bodies

def _grass(v, semis=0.0, tau=0.06):
	"""A Kenney grass footstep, trimmed to its crunch."""
	x = pitch(kenney("footstep_grass", v), semis)
	return decay(hp(x, 90), 0.03, tau)


@cue("footstep_turf", takes=4, max_len=0.18)
def footstep_turf(v, r):
	x = mix(
		(_grass(v, r.uniform(-1.5, 0.5), 0.045), 0.0, 0.0),
		(_body(v, "impactSoft_medium", 4.0, 0.03), 0.0, -9.0),
	)
	return comp(x, -18, 3, 3, 60)


@cue("land_turf", max_len=0.35)
def land_turf(v, r):
	x = mix(
		(_grass(v + 1, -3.0, 0.08), 0.0, 0.0),
		(_grass(v + 3, -1.0, 0.06), 0.035, -5.0),
		(_body(v + 2, "impactSoft_medium", -2.0, 0.07), 0.0, -2.0),
		(decay(hp(kit("foley/foley-fabric-touch"), 500), 0.02, 0.05), 0.01, -10.0),
	)
	return punch(x, -18, 3, 4, -4, 0.0)


@cue("jump", max_len=0.35)
def jump(v, r):
	"""A cleat push-off and a cloth whoosh up."""
	x = mix(
		(_grass(v + 2, 1.0, 0.04), 0.0, 0.0),
		(hp(kit(pick(["swishes-and-zips/zip-out-medium", "swishes-and-zips/zip-out-hard", "swishes-and-zips/swish-medium"], v)), 700), 0.02, -5.0),
		(decay(hp(cut(warfork(pick(["jump_1", "jump_2", "wj_2"], v)), 0.2), 300), 0.06, 0.05), 0.01, -16.0),
	)
	return comp(x, -18, 3, 4, 60)


@cue("stumble", max_len=0.5)
def stumble(v, r):
	"""Cleats scuff and scramble, then a light pad bump: off balance, not down."""
	x = mix(
		(_grass(v, -2.0, 0.05), 0.0, 0.0),
		(_grass(v + 1, 0.0, 0.04), 0.07, -3.0),
		(_grass(v + 2, -1.0, 0.04), 0.13, -5.0),
		(hp(kit("foley/foley-fabric-slide"), 400), 0.02, -8.0),
		(_smack(v + 3, "impactPunch_medium", 0.0, 250, 0.04), 0.05, -9.0),
	)
	return punch(x, -18, 3, 3, -4, 0.0)


@cue("tackle_whiff", max_len=0.45)
def tackle_whiff(v, r):
	"""A lunge grabs at air: a fast swish and a turf scuff."""
	x = mix(
		(hp(kit(pick(["whooshes/whoosh-fast-hard", "swishes-and-zips/swish-hard", "whooshes/whoosh-fast-medium"], v)), 500), 0.0, 0.0),
		(woosh(pick(["Swish 1", "Swish 4", "Classic Swish 2"], v)), 0.0, -4.0),
		(_grass(v + 1, -3.0, 0.07), 0.16, -6.0),
		(decay(hp(cut(warfork(pick(["dash_1", "jump_2", "dash_2"], v)), 0.25), 300), 0.06, 0.05), 0.02, -15.0),
	)
	return comp(x, -18, 3, 4, 60)


@cue("dive", max_len=0.75)
def dive(v, r):
	"""A full-length dive: a whoosh, a belly thud on the grass, a short slide."""
	x = mix(
		(hp(kit(pick(["whooshes/whoosh-medium-hard", "whooshes/whoosh-fast-hard", "whooshes/whoosh-medium-medium"], v)), 400), 0.0, -4.0),
		(_body(v + 1, "impactSoft_heavy", 0.0, 0.12), 0.17, 0.0),
		(_grass(v, -4.0, 0.08), 0.17, -2.0),
		(decay(hp(kit("foley/foley-fabric-slide"), 300), 0.15, 0.12), 0.2, -4.0),
		(decay(hp(cut(warfork(pick(["dash_2", "jump_1", "dash_1"], v)), 0.3), 250), 0.08, 0.06), 0.0, -12.0),
	)
	return punch(x, -18, 3, 5, -5, 0.0)


# ---------------------------------------------------------------- moves (stylized, clearly unreal)

def _whip(v):
	"""A cartoon whip crack: a fast swish into a bright snap."""
	snap = decay(hp(pitch(kenney("impactPunch_medium", v + 1), 7.0), 1500), 0.005, 0.02)
	return mix(
		(hp(kit("swishes-and-zips/swish-hard"), 900), 0.0, -2.0),
		(snap, 0.07, 0.0),
		(burst(0.05, 3000, 12000, 0.01, np.random.default_rng(v)), 0.07, -6.0),
	)


@cue("juke", max_len=0.35)
def juke(v, r):
	"""A plant-and-cut: a sharp sneaker squeak and a quick swish."""
	x = mix(
		(squeak(r.uniform(2100, 2600), r.uniform(3000, 3600), 0.09, r), 0.0, -3.0),
		(hp(kit(pick(["swishes-and-zips/swish-hard", "swishes-and-zips/swish-medium", "swishes-and-zips/zip-out-hard"], v)), 700), 0.03, 0.0),
		(_grass(v + 2, 0.0, 0.03), 0.0, -8.0),
	)
	return comp(x, -18, 3, 3, 50)


@cue("spin", max_len=0.5)
def spin(v, r):
	"""A spin move: a twirling whoosh that sweeps around."""
	tw = woosh(pick(["Twirl Smol 3", "Twirl Smol 4", "Twirl Smol 5"], v))
	x = mix(
		(cut(hp(tw, 500), 0.45, 0.12), 0.0, 0.0),
		(hp(kit("whooshes/whoosh-fast-hard"), 800), 0.12, -6.0),
		(squeak(2400, 2000, 0.06, r), 0.0, -10.0),
	)
	return comp(x, -20, 4, 3, 60)


@cue("hurdle", max_len=0.45)
def hurdle(v, r):
	"""Leaping a man: a rising whoosh up and over."""
	x = mix(
		(_grass(v + 1, 1.0, 0.03), 0.0, -4.0),
		(hp(kit(pick(["swishes-and-zips/zip-in-hard", "swishes-and-zips/zip-in-medium", "whooshes/whoosh-medium-hard"], v)), 600), 0.0, 0.0),
		(decay(hp(cut(warfork(pick(["jump_2", "wj_1", "jump_1"], v)), 0.25), 300), 0.08, 0.05), 0.01, -13.0),
	)
	return comp(x, -18, 3, 4, 60)


@cue("move_beat", max_len=0.5)
def move_beat(v, r):
	"""A move beats the tackle: a whip crack and a little rising zip, the 'gotcha'."""
	x = mix(
		(_whip(v), 0.0, 0.0),
		(hp(kit("swishes-and-zips/zip-out-hard"), 900), 0.09, -7.0),
	)
	return punch(x, -18, 3, 4, -4, 1.0)


@cue("ankle_break", max_len=0.8)
def ankle_break(v, r):
	"""Breaking a defender's ankles: a big squeak, a crunchy snap, the defender's body dropping."""
	x = mix(
		(squeak(2200, 3800, 0.12, r), 0.0, -2.0),
		(_whip(v + 1), 0.05, -3.0),
		(_crunch(pick(["breaking_03", "wood_breaking_02", "breaking_02"], v), 1800, 0.06), 0.12, -2.0),
		(_body(v + 2, "impactSoft_heavy", 0.0, 0.07), 0.28, -4.0),
		(_grass(v + 3, -4.0, 0.08), 0.28, -6.0),
	)
	return punch(x, -20, 4, 6, -6, 1.0)


# ---------------------------------------------------------------- the ball

def _leather(v, semis=3.0, hp_hz=900, tau=0.035):
	"""A bright leather slap from a real punch recording: high-passed, short, no boom."""
	x = pitch(kenney("impactPunch_medium", v), semis)
	return decay(peq(hp(x, hp_hz), 3000, 4, 1.0), 0.01, tau)


def _bounce(v, semis=0.0, tau=0.05):
	"""A football bouncing on turf: a hollow, muted 'bwomp' (a choked real tom, no ring)."""
	tom = drum(pick(["toms/tom_Szpaderski_14", "toms/tom_Szpaderski_15", "toms/tom_RMIF_22"], v))
	tom = decay(hp(pitch(tom, 5.0 + semis), 150), 0.015, tau)
	return mix((tom, 0.0, 0.0), (_grass(v, 2.0, 0.03), 0.0, -8.0))


@cue("snap", max_len=0.3)
def snap(v, r):
	"""Center snap: a leather pop into the QB's hands."""
	x = mix(
		(_leather(v, 2.0, 600, 0.04), 0.0, 0.0),
		(_body(v + 1, "impactSoft_medium", 3.0, 0.04), 0.0, -6.0),
		(decay(hp(kit("foley/foley-fabric-touch"), 500), 0.02, 0.04), 0.01, -10.0),
	)
	return punch(x, -18, 3, 4, -5, 1.0)


@cue("throw", max_len=0.5)
def throw(v, r):
	"""A pass leaves the hand: an arm whoosh and a spiral whirr."""
	x = mix(
		(hp(kit(pick(["whooshes/whoosh-fast-hard", "whooshes/whoosh-medium-hard", "whooshes/whoosh-fast-medium"], v)), 400), 0.0, 0.0),
		(cut(hp(woosh(pick(["Twirl Smol 1", "Twirl Smol 2", "Twirl Smol 6"], v)), 1200), 0.4, 0.15), 0.05, -6.0),
		(_leather(v + 2, 0.0, 700, 0.02), 0.0, -10.0),
	)
	return comp(x, -18, 3, 4, 60)


@cue("catch", max_len=0.3)
def catch(v, r):
	"""Ball into the hands and chest: a firm leather pop and a pad thump."""
	x = mix(
		(_leather(v + 1, 0.0, 400, 0.045), 0.0, 0.0),
		(_body(v + 3, "impactSoft_medium", 0.0, 0.05), 0.0, -4.0),
		(decay(hp(kit("foley/foley-fabric-touch"), 400), 0.02, 0.05), 0.012, -9.0),
	)
	return punch(x, -18, 3, 4, -4, 1.0)


@cue("swat", max_len=0.3)
def swat(v, r):
	"""A palm swats the ball down: a tiny air swish, then a bright, dry leather smack."""
	x = mix(
		(hp(kit("swishes-and-zips/swish-hard"), 1500), 0.0, -6.0),
		(_leather(v + 2, 4.0, 1200, 0.03), 0.05, 0.0),
		(burst(0.04, 2500, 9000, 0.008, r), 0.05, -9.0),
	)
	return punch(x, -18, 3, 4, -4, 2.0)


@cue("fumble", max_len=0.75)
def fumble(v, r):
	"""The ball is slapped loose: a leather crack, a cloth scramble, two bounces (second quieter)."""
	x = mix(
		(_leather(v, 3.0, 900, 0.03), 0.0, 0.0),
		(decay(hp(kit("foley/foley-fabric-slide"), 600), 0.06, 0.06), 0.02, -7.0),
		(_bounce(v, 0.0, 0.05), 0.24, -3.0),
		(_bounce(v + 1, 1.5, 0.04), 0.46, -9.0),
	)
	return punch(x, -20, 4, 4, -6, 1.0)


@cue("incomplete", max_len=0.6)
def incomplete(v, r):
	"""A pass hits the ground: a bounce, a smaller bounce, a skid."""
	x = mix(
		(_bounce(v + 2, 0.0, 0.055), 0.0, 0.0),
		(_bounce(v, 2.0, 0.04), 0.2, -7.0),
		(_grass(v + 1, -2.0, 0.05), 0.33, -12.0),
	)
	return punch(x, -20, 4, 4, -6, 1.0)


@cue("lateral", max_len=0.35)
def lateral(v, r):
	"""A pitch to a trailing man: a quick underhand swish and a soft slap."""
	x = mix(
		(hp(kit(pick(["swishes-and-zips/swish-medium", "swishes-and-zips/swish-hard", "swishes-and-zips/zip-out-medium"], v)), 600), 0.0, 0.0),
		(_leather(v + 3, 0.0, 600, 0.025), 0.0, -7.0),
	)
	return comp(x, -18, 3, 3, 50)


# ---------------------------------------------------------------- walls and fences

@cue("wall_touch", max_len=0.2)
def wall_touch(v, r):
	"""A hand or foot plants on concrete."""
	x = mix(
		(lp(pitch(kenney("footstep_concrete", v), -3.0), 6000), 0.0, 0.0),
		(_body(v + 2, "impactSoft_medium", 2.0, 0.03), 0.0, -6.0),
	)
	return comp(x, -18, 3, 3, 50)


@cue("wall_jump", max_len=0.45)
def wall_jump(v, r):
	"""Kicking off a wall: a hard concrete plant, then a whoosh away."""
	x = mix(
		(lp(pitch(kenney("footstep_concrete", v + 1), -5.0), 5000), 0.0, 0.0),
		(_body(v + 3, "impactSoft_medium", -1.0, 0.05), 0.0, -3.0),
		(hp(kit(pick(["swishes-and-zips/zip-out-hard", "whooshes/whoosh-fast-hard", "swishes-and-zips/swish-hard"], v)), 500), 0.04, -2.0),
		(decay(hp(cut(warfork(pick(["wj_1", "wj_2", "jump_1"], v)), 0.25), 300), 0.08, 0.05), 0.02, -13.0),
	)
	return punch(x, -18, 3, 4, -4, 0.0)


@cue("fence_bounce", max_len=0.7)
def fence_bounce(v, r):
	"""Bouncing off chain-link: a soft body push and a noisy fence rattle, no ring."""
	x = mix(
		(_body(v, "impactSoft_medium", -2.0, 0.06), 0.0, 0.0),
		(rattle(0.55, 2600, 1800, 9000, 0.16, r), 0.01, -2.0),
		(rattle(0.45, 900, 700, 3000, 0.1, r), 0.015, -8.0),
		(decay(hp(drum("percussion/chain_drop"), 1500), 0.05, 0.12), 0.01, -8.0),
	)
	return comp(x, -18, 3, 3, 80)


# ---------------------------------------------------------------- big moments and Yeet mode

def _fire_bed(dur, r, roar=1.0, crackle=1.0, pops=1.0):
	"""Original fire synthesis: a roaring low flame, dense crackle and a few ember pops."""
	n = int(dur * SR)
	t = np.arange(n) / SR
	# Roar: brown-ish noise, low-passed, with a slow uneven swell (the flame breathing).
	brown = np.cumsum(r.standard_normal(n))
	brown = hp(brown - np.convolve(brown, np.ones(4410) / 4410, "same"), 40, 1)
	swell = 1.0 + 0.35 * np.sin(2 * np.pi * 0.37 * t + r.uniform(0, 6)) + 0.2 * np.sin(2 * np.pi * 0.83 * t)
	flame = lp(brown, 500) * swell
	hiss = bp(r.standard_normal(n), 1500, 6000) * 0.05 * swell
	# Crackle: many short wood-snap clicks, Poisson timed, bright and dry.
	cr = np.zeros(n)
	k = int(38 * dur * crackle)
	pos = r.integers(0, n - 2000, k)
	for p in pos:
		ln = int(r.uniform(0.002, 0.012) * SR)
		cr[p: p + ln] += r.standard_normal(ln) * np.exp(-np.arange(ln) / (ln / 4)) * r.uniform(0.2, 1.0)
	cr = bp(cr, 1200, 9000)
	# Pops: a few bigger ember pops with a little body.
	pp = np.zeros(n)
	for p in r.integers(0, n - 4000, max(1, int(2.5 * dur * pops))):
		ln = int(0.03 * SR)
		pp[p: p + ln] += r.standard_normal(ln) * np.exp(-np.arange(ln) / (ln / 6))
	pp = bp(pp, 500, 5000)
	return norm(flame, 0) * roar + norm(cr, 0) * 0.55 * crackle + norm(pp, 0) * 0.5 * pops + hiss


@cue("yeet_mode_loop", takes=1, peak=-8.0, floor=-90.0)
def yeet_mode_loop(v, r):
	"""A seamless 8 s fire loop for Yeet mode: roaring flame, crackle, a slow 90 bpm throb."""
	dur, xf = 8.0, 0.5
	x = _fire_bed(dur + xf, r)
	t = np.arange(len(x)) / SR
	beat = 60.0 / 90.0
	ph = (t % beat) / beat
	throb = sine_drop(62, 48, beat, 0.08, 0.18)
	pulse = np.zeros(len(x))
	for k in range(int((dur + xf) / beat) + 1):
		i = int(k * beat * SR)
		seg = throb[: max(0, min(len(throb), len(x) - i))]
		pulse[i: i + len(seg)] += seg
	x = x + norm(pulse, 0) * 0.5
	x = comp(x, -20, 3, 10, 200)
	# Loop seam: crossfade the extra tail over the start (equal power).
	n, m = int(dur * SR), int(xf * SR)
	w = np.linspace(0, np.pi / 2, m)
	head = x[:m] * np.sin(w) + x[n: n + m] * np.cos(w)
	return np.concatenate([head, x[m:n]])


@cue("yeet_cash_in", takes=1, max_len=1.6)
def yeet_cash_in(v, r):
	"""Yeet mode lights up: a sucking swell, a huge fireball WHOOMPH, a big boom, flames roaring off."""
	swell = fade(lp(noise(0.25, r), 3000), 0.24, 0.0) * np.linspace(0.2, 1.0, int(0.25 * SR))
	fire = _fire_bed(1.4, r, roar=1.4, crackle=1.3, pops=2.0)
	fire = decay(fade(fire, 0.02, 0.0), 0.15, 0.45)
	whoomph = decay(lp(noise(0.8, r), 900), 0.03, 0.12)
	x = mix(
		(hp(swell, 300), 0.0, -8.0),
		(whoomph, 0.22, 0.0),
		(fire, 0.22, -2.0),
		(_smack(0, "impactPunch_heavy", -4.0, 80, 0.12), 0.22, -4.0),
		(decay(lp(kit("booms-and-bass/boom-hit-strong"), 400), 0.08, 0.25), 0.22, 0.0),
		(sine_drop(90, 34, 1.0, 0.06, 0.25), 0.22, -2.0),
	)
	return punch(x, -22, 4, 8, -7, 1.0)


@cue("score_sting", takes=1, max_len=1.8)
def score_sting(v, r):
	"""Touchdown sting: a big drum slam and crash, then a street air horn BRAAAP."""
	kick = decay(lp(drum("kicks/kick_marching_20_old"), 3000), 0.08, 0.2)
	snare = decay(drum("snares/snare_16x7"), 0.06, 0.18)
	crash = decay(hp(drum("cymbals/crash_UD_16"), 400), 0.2, 0.45)
	horn = airhorn([233.1, 293.7, 349.2], 1.05, r)
	horn = horn * (0.75 + 0.25 * np.sin(2 * np.pi * 7 * np.arange(len(horn)) / SR) ** 2)
	x = mix(
		(kick, 0.0, 0.0),
		(snare, 0.0, -3.0),
		(crash, 0.0, -6.0),
		(sine_drop(80, 40, 0.6, 0.05, 0.15), 0.0, -3.0),
		(horn, 0.12, -4.0),
	)
	return punch(x, -20, 3, 6, -6, 0.0)
