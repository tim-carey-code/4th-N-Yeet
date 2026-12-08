# 0013: InputService rules and couch co-op input

**Status:** accepted (Dec 2026). Chosen by Tim in the project thread, 2026-12-08, who approved every recommendation in issue #50 with one change to the gamepad testing note (question 6).

**Decision:**
1. **Shared keys.** One action per move. The match state decides which one applies (Space is jump, snap and switch defender). Rebinding warns through `InputService.find_conflicts()` but never blocks.
2. **Keys the GDD leaves open.** Pump fake `Alt`, throw-away `G`, juke `Q` / `R` (right stick on a pad) stay for the prototype. Revisit after the first playtest.
3. **Options not wired** (stick dead zones, invert axes, vibration, turbo hold vs toggle, receiver icon layout) belong to the options screen issue, not InputService.
4. **No unbinding.** A rebind keeps at least one binding per kind. The options screen offers "reset" instead. Revisit when secondary bindings are wanted.
5. **Pad disconnect.** Handling `Input.joy_connection_changed` (stale device ids, reused ids) is a follow-up, needed before the pause menu reacts to a lost pad and before co-op ships.
6. **Gamepad names.** Only `steam deck` in a pad's name gets Deck prompts. The "steam virtual" match is removed: a desktop player using Steam Input is named "Steam Virtual Gamepad" and gets Xbox prompts. Nintendo and unknown pads get Xbox prompts. **Testing:** Tim has an Xbox, a PS4 and a PS5 controller, so Xbox and PlayStation prompts and bindings can be checked on real pads any time. A Steam Deck is only borrowable now and then (Tim's girlfriend has one), so Deck checks are a periodic manual pass by a CEO, not a gate on every PR. `AGENTS.md` still says nobody has a Deck, so no Deck claim is made until a CEO runs that pass.
7. **Mouse.** Mouse buttons can be bound, but nothing is bound to the mouse by default.

**Couch co-op input:** keep the plain action names for slot 0 (single player). When a slot is assigned a device, `InputService` registers per-slot copies of every action from the same bindings, with that device's id on the events: slot 1 is `p2_move_left`, slot 2 is `p3_...`, up to `MAX_SLOTS` (4). A slot with a device only gets that device's kind of binding (pad slot: controller bindings for that pad; keyboard slot: keyboard bindings), so `Input.get_vector()` polling is per player. Rebinds apply to every slot's copy. The player controller takes `action_prefix = InputService.slot_prefix(slot)`. Last-used-device tracking (prompt glyphs) follows slot 0 only; `get_slot_device_type(slot)` gives a slot's own pad family.

**Why:** Polling merges every pad when events are registered for any device, so two players would share one move vector. Per-slot actions are cheap now and expensive once every system reads input. The rest are the issue's recommendations, taken as written.

**Consequences:**
- One keyboard slot at most: two players cannot share the keyboard. `assign_device` warns if two slots take it.
- If a slot's device is unplugged, its actions keep the old id until a follow-up (item 5) re-assigns it.
- Match setup must assign slot 0 before (or with) any other slot. A slot 0 with no device still hears every pad, so player 1 would also move with player 2's pad.
- Assigning devices rebuilds every action, so do it in the lobby, not during a match.
- No change to `project.godot` (actions are registered at runtime).
- GDD 14's Input row notes the per-slot actions.
