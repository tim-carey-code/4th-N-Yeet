---
name: ai-sim-report
description: Run the headless 500-game AI-vs-AI simulation and write a report (completion rate, yards per play, scores, which plays win). Use after every AI or balance change, and for QA's weekly sim report.
---

# AI-vs-AI sim report

From `docs/gdd/07-ai-play-calling-players-and-difficulty.md`: "a headless mode runs AI-vs-AI games at high speed and writes a report ... The QA and AI agents run 500 games after every AI change."

1. The headless sim is `scenes/tools/ai_sim.tscn` (issue #26). Import once, then run:
   `godot --headless --path . res://scenes/tools/ai_sim.tscn -- --games 500 --seed 1`
   Options: `--config res://data/sim/<file>.tres` (default `sim_7v7.tres`), `--games N`, `--seed N`, `--out <folder>` (default `reports/ai_sim`, ignored by git). It writes a `.md` report and a `.json` with the same numbers, and exits 1 on timeouts, stuck games or plays that could not start (the report lists them with seeds). Same seed, same JSON, byte for byte.
2. Run 500 games headless on the base branch (or `main`) with a fixed seed, then on your branch with the same seed, difficulty and team size. Run 7v7; add 11v11 once it exists.
3. Report a before/after table with at least:
   - completion rate
   - yards per play (run and pass)
   - average score and score spread
   - which plays win most and least often
   - any crashes, stuck games or timeouts, with seeds to reproduce
4. Call out every metric that moved more than you expected, and say whether it was the goal of the change.
5. Run the 500 games locally. Never add the sim to CI without a CEO OK: it would break the free-tier limits in CLAUDE.md "CI cost".
6. Save the report as a PR comment or in the PR's "How it was tested". Do not commit large raw logs.
7. A swing that players will feel in a difficulty profile needs a human OK. Name it under "Needs a CEO decision?".
