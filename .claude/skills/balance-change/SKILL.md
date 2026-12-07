---
name: balance-change
description: Make a balance change (ratings, speeds, difficulty, progression) as a data edit with old-to-new values, a rationale and a before/after sim. Use for any number players will feel.
---

# Balance change

Matches the Balance change issue template and the Game Designer and AI Programmer role files.

1. Start from a `balance` issue. If there is none, create one (`plan-issues` skill).
2. Find the values in `data/` (`.tres` or JSON). If a value is hard-coded in a script, move it to `data/` first, in the same PR or a separate one.
3. If the change alters a rule in `docs/gdd/03-rules-of-the-game.md`, stop and write a `decision-record` first. It needs a CEO OK.
4. Run the `ai-sim-report` skill on the current values to get a baseline.
5. Edit only the data. Record each change as `file: key old -> new`.
6. Run the sim again with the same seed and game count, and compare.
7. Write a short rationale: the playtest note, sim result or design goal behind it.
8. Difficulty profile numbers players will feel need a human OK before merge (`studio/agents/ai-programmer.md`). Ask in the PR.
9. Open the PR with the `open-pr` skill. Put the old -> new table and both sim summaries in "How it was tested".
