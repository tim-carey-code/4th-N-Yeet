# 0010: Lob speed is downfield speed, with a minimum apex

**Status:** accepted (Dec 2026). Chosen by Tim in the team chat, 2026-12-07 (option a on PR #43).

**Decision:** The "lob pass speed" in `docs/gdd/04-field-walls-and-physics.md` is how fast the ball travels **downfield** (horizontal speed), not how fast it leaves the QB's hand. A lob's flight time is its distance divided by that speed. If that arc would peak lower than the **lob minimum apex**, the lob is floated higher (and so travels downfield slower) so it still clears defenders. Bullet pass speed stays a **launch speed** on the low, flat arc.

**Why:** As a launch speed, 16 m/s under 1.15x gravity caps a lob at about 22.7 m (about 25 yd) and hangs 2.3 to 2.9 s, so deep lobs and lobs that lead a receiver at turbo speed were impossible, and every deep pass would have to be a bullet. As a downfield speed, every distance on the field is reachable: a 40 m lob takes 2.5 s and peaks about 10.6 m up.

**Consequences:** `PassTuning.lob_speed` is documented as downfield speed and a `lob_min_apex_m` value is added (start 4.5 m, above a standing defender's reach plus jump). `max_flight_time` must allow a full-field lob (about 4.6 s at 16 m/s). The lob speed range by rating (13 to 19 m/s) keeps its numbers with the new meaning.
