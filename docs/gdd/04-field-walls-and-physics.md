# Field, walls and physics

The field is 50 yards between goal lines plus two 8-yard end zones, 32 yards wide, fully enclosed by walls. That is much shorter and narrower than a regulation pro field (100 x 53.3 yards). It suits 7 players, keeps big plays frequent, and puts the sideline walls in play on routine plays (#278). All sizes live in an arena data file so 11v11 can use a wider field later.

**Field layout**

| Element | Size | Notes |
| --- | --- | --- |
| Playing field | 50 yd x 32 yd (45.7 m x 29.3 m) | 1 Godot unit = 1 meter. Store yards in data, convert in code. |
| End zones | 8 yd deep each (66 yd end to end) | Back walls double as wall-catch surfaces. |
| First-down line | One moving marker: 15 yards past the line of scrimmage (11v11: 10 yards). Arenas can still list fixed lines instead | Bold yellow on the turf, visible from the camera. See decision 0011. |
| Yard lines | Every 10 yards | Thin white lines. |
| Apron | 1 yd between painted sideline and wall | Still in play. |
| Walls | 3 m (about 10 ft) tall | Height tuned so wall runs look big but stay readable. |
| 11v11 option (later) | 100 yd x 53.3 yd | Same arena system, different data file. |

**Wall types** (tagged by physics layer, so code reads the surface type):

- **Concrete / brick:** wall run, wall jump, wall catch, wall throw all allowed.
- **Padded billboard:** same as concrete, softer hit sound, ad space for fictional sponsors.
- **Chain-link fence:** no wall run. Players bounce off with a rattle. Creates "dead" zones that change strategy per arena.
- **Corners:** no wall moves within 2 m of a corner, to stop camera and animation glitches.

**Physics approach**

- **Players are kinematic** (`CharacterBody3D`), moved by our own code using ratings for speed and acceleration. Rigid-body players feel floaty and are hard to control.
- **Contact is resolved by rules, then shown by animation.** When a tackler reaches a carrier, a contest compares momentum (mass x speed) plus ratings and picks an outcome: broken tackle, stumble, wrap, or big hit. The outcome plays a paired animation. Big hits use authored animated reactions, not ragdolls (`docs/decisions/0017-animated-reactions-not-ragdolls.md`).
- **Passes fly on a solved arc**, not a free rigid body. At throw time we compute the landing point (receiver's predicted position + lead) and solve a parabola for the chosen speed. This keeps passes fair and lets the camera track them.
- **Loose balls** (fumbles, tipped passes, dropped laterals) switch to a rigid body with an oblong collision shape and high bounce for chaos.
- **Jolt physics** (built into Godot 4) for collisions and the loose ball.

**Starting tuning values** (designer agent owns these as data; CEOs tune by feel):

| Value | Start at | Range by rating |
| --- | --- | --- |
| Top speed, no turbo | 8.0 m/s | 6.65 to 8.65 m/s |
| Turbo multiplier | 1.25x | Fixed |
| Time to top speed | 1.1 s | 0.725 to 1.475 s |
| Lob pass speed (downfield) | 16 m/s | 13 to 19 m/s |
| Lob minimum apex | 4.5 m | Fixed |
| Bullet pass speed | 24 m/s | 19 to 28 m/s |
| Gravity on the ball | 1.15x real | Tune for snappier arcs |
| Standing jump reach (hands) | 2.6 m | Height + jumping rating |
| Wall jump extra height | +1.2 m | Fixed, + jumping rating |
| Hit-stop on big hit | 80 ms | Option slider 0 to 120 ms |

Lob speed is how fast the ball travels downfield, not how fast it leaves the hand; short lobs are floated up to the minimum apex so they clear defenders. Bullet speed is the launch speed. See `docs/decisions/0010-lob-speed-is-downfield-speed.md`.

**Juice that makes physics feel good:** hit-stop frames, camera shake, rumble, dust and turf particles, slow-mo on wall catches and big hits (option), and crowd reaction spikes.
