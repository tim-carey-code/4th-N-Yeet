---
name: decision-record
description: Write a numbered decision record (ADR) in docs/decisions/ for a settled or proposed choice. Use before any rule change, architecture change, or when someone tries to re-open a settled decision.
---

# Decision record

Settled choices live in `docs/decisions/` so nobody re-argues them. Agents propose; CEOs accept.

1. Read every file in `docs/decisions/` first. If the choice is already settled, do not re-open it: write a new record that proposes a change and names the one it would replace.
2. Number it next in sequence: `NNNN-short-kebab-title.md` (look at the highest existing number).
3. Use the same shape as the existing records:
   ```markdown
   # NNNN: <the decision in one line>

   **Status:** proposed (<Mon YYYY>)

   **Decision:** <what is decided, in plain words>

   **Consequences:** <what changes in code, data and docs, and what becomes harder later>
   ```
   Add **Context** or **Alternatives** sections only when they help.
4. An agent writes `proposed`. Only a CEO changes it to `accepted`. Anything big (milestone scope, team names, store page, release, money, legal) needs both CEOs.
5. A rule change to `docs/gdd/03-rules-of-the-game.md` needs this record and a CEO OK before the GDD or data changes.
6. Open it as its own PR (`open-pr` skill) and put the question in "Needs a CEO decision?".
