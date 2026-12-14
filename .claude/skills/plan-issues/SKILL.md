---
name: plan-issues
description: Turn a CEO milestone goal, or Friday playtest feel notes, into GitHub issues with acceptance criteria, owner agent, size and milestone. Use for Producer backlog work.
---

# Plan issues

This is step 2 of "How work flows" in `docs/gdd/02-studio-setup-two-ceos-and-an-ai-dev-team.md`.

0. Check it is not already planned: search open issues (`gh issue list --label later`, plus keywords) and `docs/backlog.md`. If it is, say so with the issue link; do not re-plan or file a duplicate.
1. Read the goal (or feel notes), `docs/gdd/17-roadmap-and-milestones.md` for the current phase and its must-have list, and the GDD pages the goal touches.
2. Split it into issues small enough for one branch and one PR each. For every issue pick the matching template in `.github/ISSUE_TEMPLATE/` and fill every section:
   - **Feature** (`feature`): goal and source GDD page, acceptance criteria as checkboxes a test or demo can prove, owner agent, size S/M/L, milestone, 7v7 and 11v11 note.
   - **Bug** (`bug`): what happened, what should happen, steps, build and platform, evidence, severity.
   - **Asset request** (`asset`): what, style references, budget, source and tool, owner agent.
   - **Balance change** (`balance`): data files and old to new values, why, how it is checked.
3. Pick the owner role and the reviewers from the routing table in `studio/STUDIO.md`, and write both in the issue (owner agent, plus reviewers under Notes). Name the skills the owner should load. If a task spans roles, split it.
4. Anything new that is not on the current phase's must-have list goes to the next phase. Do not change a milestone's scope or gate criteria: ask both CEOs.
5. For feel notes, quote the CEO's note in the issue so the owner sees the original wording. Don't turn feel notes into specific numbers: leave values to the Game Designer and the `balance-change` flow.
6. List the issues you created (number, title, owner, size) in your report, plus any question for the CEOs.
