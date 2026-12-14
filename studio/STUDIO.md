# The 4th N Yeet studio

Two co-CEOs and twelve AI roles. This page is the map: who does what, who reviews it, and which skill to use. `AGENTS.md` holds the rules and wins on any conflict. `docs/gdd/02-studio-setup-two-ceos-and-an-ai-dev-team.md` has the original plan.

Names in this page are checked by CI (`tools/ci/check_studio.sh`): a role written as `@qa` must be a file in `studio/agents/`, and a skill written as `/run-checks` must be a folder in `.claude/skills/`.

## Org chart

```
Tim and Nick (co-CEOs): direction, art and feel approval, every merge
 ├─ Creative:     @art-director · @technical-artist · @audio-designer
 ├─ Production:   @producer · @game-designer · @qa · @release-manager
 └─ Engineering:  @lead-engineer
                   └─ @gameplay-programmer · @ai-programmer · @ui-ux-engineer · @tools-engineer
```

Roles are hats, not headcount. One agent wears one role per task, and a small task needs no role at all. Role scope, inputs and "must ask a human before" live in `studio/agents/<role>.md`, and "Who owns which path" in `AGENTS.md` says who edits what.

## Role or skill

- A **role** is a point of view with a scope: what it owns, what it reads first, what it must take to a CEO. Use a role when the task needs that judgment, or a second opinion that is not the author's.
- A **skill** is a procedure any role can follow. Repeatable steps go in a skill, never in a role file, and a skill never assumes a role.

## Routing

The coordinator (the session a CEO talks to) and the Producer use this table to pick the lead, the reviewers and the skills. Keep a task to one lead where you can.

| The ask | Lead | Reviews | Skills |
|---|---|---|---|
| Turn a goal or feel notes into issues | `@producer` | `@lead-engineer` | `/plan-issues` |
| Status note, milestone report, risks | `@producer` | CEOs | `/status-report` |
| New mechanic, move, tackle, ball or pass code | `@gameplay-programmer` | `@lead-engineer`, `@qa` | `/run-checks` |
| Match rules, state machine, autoload, architecture | `@lead-engineer` | CEO | `/decision-record` |
| Plays, formations, teams, ratings, difficulty numbers | `@game-designer` | `@lead-engineer`, `@qa` | `/balance-change` |
| Coach AI, player brains | `@ai-programmer` | `@lead-engineer`, `@qa` | `/ai-sim-report` |
| Menu, HUD, play-call screen, input glyphs | `@ui-ux-engineer` | `@art-director`, `@qa` | `/run-checks` |
| Editor plugin, import script, CI, export build | `@tools-engineer` | `@lead-engineer` | `/run-checks` |
| Concept, art bible, an AI art batch | `@art-director` | CEOs | `/log-asset-prompt` |
| Model, rig, retarget, jersey shader, LODs | `@technical-artist` | `@art-director` | `/log-asset-prompt` |
| Move clips and animation batches (`docs/tools/animation-workflow.md`) | `@technical-artist` | `@art-director`, independent Opus review | `/open-pr` |
| SFX, music, announcer, bus layout | `@audio-designer` | CEOs | `/log-asset-prompt` |
| Test plan, bug triage, sim run, Deck-readiness check | `@qa` | `@lead-engineer` | `/ai-sim-report` |
| Steam page, depots, store copy, AI disclosure | `@release-manager` | both CEOs | `/log-asset-prompt` |
| Any PR before it goes to a CEO | the PR's lead | the gate below | `/open-pr`, `/review-pr` |

## Review gates

Every PR passes the gate for each discipline it touches before it is marked ready. The gate is run by an agent that did not write the work: another role, or the other account's bot (`AGENTS.md`, "Cross-review"). The universal checks are in `studio/cross-review-checklist.md`.

| Discipline | Gate | Blocking checks, on top of the universal ones |
|---|---|---|
| All | `@qa` | `Import and test` is green on the head SHA; tests mirror `scripts/`; the PR names its issue |
| Code | `@lead-engineer` | Systems talk through the match state machine and `Events`; shared files (`project.godot`, autoloads) only in their own PR; autoloads, the state machine and the Godot version go to a CEO |
| Rules and balance | `@game-designer` | Numbers and rules live in `data/`; a rule change has a decision record first; before/after sim attached (`/balance-change`) |
| AI | `@ai-programmer` | 500-game AI-vs-AI report with before/after figures (`/ai-sim-report`) |
| UI | `@ui-ux-engineer` | 1280x800 screenshots, smallest text at least 9 px, text through translation tables, no claim of a real Deck test |
| Art and animation | `@art-director` | Prompt logged in `art/prompts/`, budgets met, no raw FBX, Git LFS tracked, a CEO has seen anything player-facing |
| Audio | `@audio-designer` | Bus layout and levels hold; prompts or sources logged; a CEO has heard new sounds |
| Build and CI | `@tools-engineer` | CI stays inside `CLAUDE.md` "CI cost"; exports never run on PRs |
| Release | `@release-manager` | Store copy and the AI disclosure match `art/prompts/`; money, legal and release go to both CEOs |

A reviewer posts the verdict in the shape `/review-pr` gives: Verdict, Must fix, Nice to have, Needs a CEO. Only a CEO merges.

## Keeping this page true

When a role or skill is added, renamed or removed, change this page in the same PR. CI fails if it names something that does not exist, or leaves out a role or skill that does. Edits to `studio/` and `.claude/` need a CEO's name in the PR body.
