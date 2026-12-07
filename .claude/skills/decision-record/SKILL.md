---
name: decision-record
description: Write a numbered decision record (ADR) in docs/decisions/ for a new choice. Use before any rule or architecture change. If a choice is already settled, point to its record instead; write a superseding proposal only when a CEO asks for one.
---

# Decision record

Settled choices live in `docs/decisions/` so nobody re-argues them. Agents propose; CEOs accept.

1. Read every file in `docs/decisions/` first. If the choice is already settled, do not re-open it: point to the existing record. Write a superseding proposal, naming the record it would replace, only when a CEO asks for one.
2. Number it next in sequence: `NNNN-short-kebab-title.md` (look at the highest existing number).
3. Use the same shape as the existing records:
   ```markdown
   # NNNN: <the decision in one line>

   **Status:** proposed (<Mon YYYY>)

   **Decision:** <what is decided, in plain words>

   **Why:** <the reason, in one or two sentences>

   **Consequences:** <what changes in code, data and docs, and what becomes harder later>
   ```
4. An agent writes `proposed`. Only a CEO changes it to `accepted`. Anything big (milestone scope, team names, store page, release, money, legal) needs both CEOs.
5. A rule change to `docs/gdd/03-rules-of-the-game.md` needs this record and a CEO OK before the GDD or data changes.
6. Open it as its own PR (`open-pr` skill) and put the question in "Needs a CEO decision?".
