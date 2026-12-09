# 0015: Audio buses live in default_bus_layout.tres with a limiter on Master

**Status:** proposed (Dec 2026). Proposed by the Audio Designer in issue #227 after the 2026-12-08 playtest.

**Decision:**
1. The six buses (Master, Music, SFX, Announcer, Crowd, UI) are defined in a canonical `default_bus_layout.tres` at the project root, which Godot loads at startup. Every non-Master bus sends to Master; volumes and sends match what `AudioService.ensure_buses()` used to create.
2. Master carries an `AudioEffectHardLimiter` with `ceiling_db = -1.0` (Godot 4.7's non-deprecated limiter; -1 dB matches the GDD's -1 dBTP export target). It is the safety net that keeps overlapping voices (up to `max_voices = 8` in the SFX catalog) and hot sliders from clipping the output.
3. `AudioService.ensure_buses()` stays as is: it skips buses the layout already provides, so the autoload needs no change and the code path remains a fallback for projects without a layout file.

**Why:** The 2026-12-08 playtest found the placeholder mix piercing and clipping-prone. Softer WAVs and lower cue levels (issue #227) shrink the problem; a limiter on Master is the guarantee. Buses are audio design territory (see the Audio Designer role file), and the comment in `audio_service.gd` already anticipated "a future bus layout file takes over" — this is that file, without touching an autoload.

**Consequences:**
- Bus changes (order, sends, the limiter) are edited in `default_bus_layout.tres`, not in code; the layout wins because `ensure_buses()` defers to existing buses.
- A test pins the limiter (`test_master_bus_has_a_safety_limiter`) and one pins the softened WAV peaks (`test_wav_peaks_stay_soft`), so the safety net cannot silently disappear.
- Removing the limiter later is a deliberate act: delete it from the layout and delete the test.
- The limiter delays the Master bus by its fixed internal lookahead (~2 ms attack window, no knob exposed). That is far below the driver buffer latency and imperceptible for match SFX and announcer; it is the price of peak prediction, and Godot's docs recommend a Master limiter as standard practice.
- If a future bus layout adds buses, `AudioService.BUS_SETTINGS` must gain matching entries for sliders.
