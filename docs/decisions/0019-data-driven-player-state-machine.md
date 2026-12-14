# 0019: Player states are one queue per player, with handlers in GDScript and tuning in `.tres`

**Status:** accepted by Tim (CEO) on 2026-12-12 (Dec 2026). Issue #619. It builds on decision 0018 (also proposed) and on the clean-room Spec 1, which is still a private draft; this record holds behaviour only, no reference values, and is finalized against the approved spec.

**Decision:** Every player gets one `PlayerStateQueue`. A registry maps stable state IDs (`StringName`, for example `&"run"`, `&"cut"`, `&"tackle"`) to GDScript handlers and to typed `.tres` tuning (decision 0009). Handlers hold no per-player data: all mutable state lives on the player's own queue and message, so one handler and one tuning resource are shared by every player, in 7v7 and 11v11. Nothing hard-codes a team size.

**1. Shared contract**
- **Same intents for humans and AI.** Human controls and the AI both produce the same per-tick intent set (move vector, turbo, juke, dive, jump and so on). Handlers cannot tell who produced it.
- **Handler hooks.** `enter` (state becomes head; may finish at once), `handle_input` (consumes this tick's intents), `update` (advances the state; runs when `handle_input` does not finish it), `can_interrupt` (may another state replace this one now) and `exit` (teardown). Both `handle_input` and `update` return true when the state is finished.
- **Events in.** Contact and ball events reach the head through `notify(event_id, data)`. A handler never reaches into another player.
- **Transitions out.** A handler asks for a change with a `PlayerStateMessage` (state ID, integer args, payload). The queue decides whether it replaces, interrupts or waits behind the head. Queue depth is bounded.
- **Frame order.** Where the input, update, contact and queue passes sit inside the 60 Hz tick is decided in #621, not here.

**2. Cleanup semantics (to settle before any live handler depends on them)**
Draft PR #665 skips `exit` on natural completion, on forced replacement and on delayed promotion, so a state that sets flags or holds a lock in `enter` can leak them. Proposed rule: **`exit` runs exactly once for every state that ran `enter`, on every path that ends it.**
- Natural completion (`handle_input` or `update` returns true): `exit`, then the next state's `enter`.
- Interruption allowed by `can_interrupt`: `exit`, then `enter`.
- Forced replacement (a tackle, a down, a whistle): `exit` on the old head, then `enter`. `can_interrupt` is skipped, `exit` is not.
- Delayed promotion (the one pending message): promotes through the same path, so `exit` runs on the old head.
- Drop of the head: `exit`, then the next queued state's `enter`.
- Reset (new play, new half): `exit` on the head, then the queue and the pending message are both cleared, so nothing from the last play fires in the next one. A bare `clear()` that skips `exit` is for tests only, or is removed.
- A handler's `exit` must not enqueue or replace states; it only tears down.
- Gate: frame-by-frame gdUnit4 tests must prove each path above (enter and exit counts per state, ordering, and no pending message after a reset) before any live handler depends on the queue. This lands in #620.

**3. Migration gate is parity**
Moving behaviour into states (#622) must not change feel.
- Order, in reviewable slices: run and cut first, then carrier moves, wall moves, tackle, catch, down.
- Each slice runs same-seed before/after drills for both 7v7 and 11v11 and compares them with `feel_diff --exact --strict` (`docs/tools/feel_diff.md`). Any difference blocks the slice.
- The existing test suite passes unchanged.
- Each slice removes the matching flags from `player_controller.gd` as its state takes ownership, so the old and new paths never both run.

**Why:** Today moves are flags on one controller, and every new move touches all of them. One queue with one handler per state gives tackles, wall moves and reactions a single place to interrupt, queue and clean up, lets tuning stay data, and lets AI and humans share the same code path. Writing the cleanup rule and the parity gate down first is cheaper than finding leaked state or drifted feel after the ports.

**Consequences:**
- #620 (queue core) must follow section 2 and ship the frame-by-frame tests; PR #665 needs the cleanup fixes before it lands.
- #621 fixes the frame order; #622 does the ports under the parity gate. #622 may be split per behaviour.
- Each state gets a typed tuning `Resource` in `data/`, with a note naming the spec it came from (decision 0018). No reference code, names or values go in this repo.
- Feel-diff and drills (#616, #618) become the migration test. A deliberate feel change needs its own record and a CEO sign-off, not a refactor PR.
- Works the same for 7v7 and 11v11.
