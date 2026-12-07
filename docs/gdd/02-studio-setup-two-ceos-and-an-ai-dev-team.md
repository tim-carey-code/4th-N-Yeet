# Studio setup: two CEOs and an AI dev team

You and Nick are co-CEOs. You set direction, approve anything players see or feel, and merge to main. A Producer agent runs the AI team day to day and reports to both of you. Agents write code, data, docs and prompts. Humans judge fun, look and sound, because agents cannot playtest.

**Studio structure** (2 CEOs, 12 agents in 3 groups). A Producer agent runs the team; CEOs approve every visual and every merge.

- **Co-CEOs: you and Nick.** Set direction, approve art and feel, playtest every Friday, merge to main, sign off milestones.
- Three groups report to both CEOs:

| Creative | Production | Engineering |
| --- | --- | --- |
| Art Director | **Producer** | **Lead Engineer** |
| Technical Artist | Game Designer | Gameplay Programmer |
| Audio Designer | QA | AI Programmer |
| | | UI/UX Engineer |
| | | Tools Engineer |
| | | Release Manager |

The Producer turns CEO goals into issues for all three groups; the Lead Engineer reviews code before a CEO merges it.

**No fixed split between the two CEOs.** You and Nick share every area: art, feel, code, builds, money and legal. Either of you can approve work and merge to main; anything big (milestone scope, team names, store page, release) needs both of you.

**The AI team** (each agent is a role prompt file in the repo, run as Claude Code subagents or through your existing agent runner):

| Agent | Owns | Produces | Reports to |
| --- | --- | --- | --- |
| Producer | Backlog, milestones, risks, standups | Daily status note, weekly milestone report, task breakdowns | Both CEOs |
| Game Designer | Rules, balance, playbooks, progression math | GDD pages, balance tables, play data files | Producer |
| Lead Engineer | Architecture, code standards, code review | Design notes, PR reviews, refactors | Both CEOs |
| Gameplay Programmer | Player controller, moves, ball physics, walls, tackles | GDScript systems + tests | Lead Engineer |
| AI Programmer | Play-calling AI, player AI, difficulty curve | AI systems, headless sim reports | Lead Engineer |
| UI/UX Engineer | Menus, HUD, play-call screen, options, rebinding | UI scenes, themes, input glyph system | Lead Engineer |
| Tools Engineer | Play editor plugin, import scripts, CI builds | Editor plugins, Blender Python scripts, GitHub Actions | Lead Engineer |
| Art Director | Style guide, prompt library, asset consistency | Prompts for GPT/Gemini/Meshy, review notes on every asset | Both CEOs |
| Technical Artist | Blender cleanup, rigging, retargeting, shaders, LODs | Import-ready .glb files, jersey/number shader, perf budgets | Both CEOs |
| Audio Designer | Sound list, mix, announcer script, Godot audio buses | SFX spec, Reaper templates, bus layout | Both CEOs |
| QA | Test plans, automated tests, bug triage | gdUnit4/GUT tests, AI-vs-AI sim runs, bug reports | Producer |
| Release Manager | Steam page, depots, Deck and Linux checks | Store copy, build checklists, patch notes | Both CEOs |

**How work flows**

1. CEOs set the milestone goal and its exit criteria (see the roadmap section).
2. Producer breaks it into GitHub issues, each with acceptance criteria, an owner agent and a size.
3. An agent works on a branch, writes tests, opens a PR with a short demo note (GIF or test output).
4. Lead Engineer agent reviews code; Art Director reviews anything visual.
5. A human merges. Nothing reaches main without a CEO click.
6. Friday: both CEOs play the latest build for 30 minutes and file "feel" notes; Producer turns them into issues.

**Approval gates (human only):** final art and logos, team names, anything legal or money, merges to main, milestone sign-off, store page, release.

**Repo scaffolding the agents need:**

- `AGENTS.md` (or `CLAUDE.md`): code style, folder layout, how to run tests, "never commit Mixamo FBX source to a public place", definition of done.
- `/studio/agents/<role>.md`: one role prompt per agent (scope, inputs, outputs, what it must ask a human about).
- `/docs/gdd/`: this plan split into markdown pages, so agents read the same source of truth.
- `/docs/decisions/`: one short file per decision (ADR style), so agents stop re-litigating settled choices.
- Issue templates: feature, bug, asset request, balance change.
