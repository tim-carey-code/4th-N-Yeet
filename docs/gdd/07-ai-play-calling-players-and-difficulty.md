# AI: play calling, players and difficulty

AI runs at two levels: a coach that picks plays, and 13 player brains (everyone the human isn't controlling) that execute them. Difficulty is a set of numbers fed to both, so the season can raise it a little each game.

**Coach AI (play calling)**

- Scores every play in the book with a weighted sum: situation fit (down, distance to the next first-down line, field position, score, time left) + counter value against the opponent's recent tendencies + a randomness term.
- Tracks the opponent's last 10 calls ("they've thrown deep 3 times on 1st down") and leans toward the counter tags.
- Calls audibles at higher difficulty: reads the defensive look (how many defenders near the line, safety depth) and switches to a hot answer, e.g. HB Screen against a 5-man front.
- Picks run or pass tries after touchdowns based on score and difficulty.
- Same system powers the human's "Coach pick" button, at a fixed medium skill.

**Player AI**

- **Built as a simple state machine per player** (pre-snap, assignment, react to ball, pursue, tackle/block, celebrate), using Godot's navigation and our own steering. A behavior-tree add-on is optional; the state count is small enough to hand-write.
- **Receivers** run route waypoints with speed from ratings, then break off to attack the ball when it's thrown. At the wall they decide whether to wall-catch.
- **QB** reads receivers in `read_order`, each with a time window. Checks pressure each frame; scrambles or throws away under pressure based on awareness rating.
- **Blockers** pick the most dangerous rusher in their zone; HB check-releases after 1.5 s if no rusher comes.
- **Ball carrier AI** (for AI teams) scores the space ahead with a simple potential field (open lanes pull, defenders push) and fires moves when a tackler closes inside a trigger distance.
- **Man coverage** trails the receiver with a reaction delay. **Zone** drops to a landmark, then sticks to the most dangerous receiver in its area. **Pursuit** aims at the carrier's predicted intercept point, not his current position. **Defender IQ** (2026-12-16, a snap-and-run QB scored almost every time): pursuers turbo when the carrier is near, the QB counts as scrambling just before he crosses the line, some defenders read a juke, spin or wall jump and wait it out instead of lunging into it, cover defenders play the route a beat ahead, and a zone defender with an empty zone cheats toward the nearest receiver. Numbers in `DefenseAITuning` (Defender IQ group); measure with `tools/godot/snap_run_probe.tscn`.
- **Press jam.** Before the snap, some CPU man defenders step up in front of a receiver near the line. At the snap the defender jams him: the receiver crawls and is shoved sideways for about half a second (longer against a stronger defender). A human receiver breaks free by pressing juke, spin or stiff arm twice; a CPU receiver sometimes shakes it on his own. The one who beats the jam leaves the defender stalled for a beat. Numbers: `data/rules/press_jam_tuning.tres` (all guesses). The jam plays the press_jam clips on both bodies, and a human receiver sees the same "mash to break free" prompt as a grab.
- **Tackle decisions:** pick big hit vs safe tackle vs dive by distance, rating and difficulty.

**Difficulty knobs** (all data; one profile per level, blended for the season ramp):

| Knob | Rookie | Pro | All-Pro | Legend |
| --- | --- | --- | --- | --- |
| Reaction delay (man coverage, pursuit) | 0.45 s | 0.25 s | 0.20 s | 0.12 s |
| QB read accuracy | 60% | 75% | 88% | 95% |
| Pursuit angle quality | 0.5 | 0.7 | 0.85 | 1.0 |
| Defender IQ (pursuit turbo, QB run read, reading jukes and spins, jumping routes, zone shading) | 0.3 | 0.8 | 0.9 | 1.0 |
| Move usage by AI carriers | Rare | Normal | Often | Smart, counters your tackle |
| Coach tendency tracking | Off | Last 5 plays | Last 10 plays | Last 10 + audibles |
| Opponent rating bonus | -5 | 0 | +3 | +6 |
| Comeback assist (option) | Strong | Light | Off | Off |

**Testing the AI without humans:** a headless mode runs AI-vs-AI games at high speed and writes a report (completion rate, yards per play, scores, which plays win). The QA and AI agents run 500 games after every AI change to catch broken balance before a CEO ever plays it.
