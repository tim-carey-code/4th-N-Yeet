---
name: status-report
description: Write the Producer's daily status note or weekly milestone report, including the risk list. Use when the CEOs ask where things stand, or on the Friday playtest day.
---

# Status report

The Producer reports to both CEOs (`studio/agents/producer.md`).

1. Gather facts, do not guess: open and recently closed issues and PRs, CI on open PRs and the last merged PR (CI does not run on `main`; see CLAUDE.md "CI cost"), the current phase in `docs/gdd/17-roadmap-and-milestones.md` and its must-have list, and `docs/gdd/18-things-we-might-have-overlooked-risks-and-legal.md` for risks.
2. **Daily note** (short): done since last note, in progress (issue, owner agent), blocked and what unblocks it, what needs a CEO.
3. **Weekly milestone report**:
   - Milestone and weeks to its gate.
   - Must-have list with done / in progress / not started.
   - Merged this week (PR links).
   - Risk list: new, changed or retired risks, each with owner and next step.
   - Decisions waiting on a CEO, each as one question.
   - Anything pushed to the next phase, and why.
4. Link every item. Keep it short enough to read in two minutes.
5. Never mark a milestone's exit criteria as passed. That is a CEO sign-off.
