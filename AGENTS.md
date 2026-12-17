# AGENTS.md: rules for every agent and human in this repo

Read [`studio/STUDIO.md`](studio/STUDIO.md) first: it says who does what, who reviews it and which skill to use. This file holds the rules and wins on any conflict.

This is 4th N Yeet, a 3D arcade football game in Godot 4.7 (GDScript). Read `docs/gdd/` for the design and `docs/decisions/` for settled choices before changing a rule.

## Who decides
- Two co-CEOs: Tim (`tim-carey-code`) and Nick (`nnoWaK1103`). Agents are never a CEO. Only a CEO merges to `main`.
- Creative approvals (art, logos, animation feel, audio): either CEO.
- Technical approvals (architecture, builds, Steam): either CEO.
- Anything big (milestone scope, team names, store page, release, money, legal): both CEOs.
- Never decide these yourself. Ask in the PR or issue.

## Working rules
- One issue, one branch, one PR. Branch names: `feature/<issue#>-<short-name>`, `fix/<issue#>-<short-name>`, `asset/<issue#>-<short-name>`. If your tool picks the branch name (Claude Code cloud sessions use `claude/...`), keep it and name the branch in your claim comment.
- Every PR needs: what changed, how it was tested, and a short demo (GIF or test output) if it touches gameplay or UI.
- Run only the affected test folders locally (`godot ... GdUnitCmdTool.gd -a res://tests/scripts/player -c`, repeat `-a` for more). CI runs the full suite once per PR, in parallel shards, so do not run the whole suite locally unless you changed shared code (autoloads, `data/`, `project.godot`).
- Tests are required for gameplay logic. Use gdUnit4 (vendored in `addons/gdUnit4/`; CI runs only gdUnit4); headless AI-vs-AI runs for AI changes.
- Rules, balance and teams live in `data/` as Godot `.tres` resources (`docs/decisions/0009-game-data-as-tres.md`). Save games stay JSON in `user://`. Do not hard-code numbers in scripts.
- No hard-coded team size. Everything must work for 7v7 and the future 11v11 (see `docs/gdd/04-field-walls-and-physics.md`).
- Player-facing text goes through the translation tables, never hard-coded in scenes.
- Keep every player-facing AI-generated asset's prompt and chosen output in `art/prompts/` with date and tool (needed for the Steam AI disclosure).

## Before you plan new work
Before you propose, plan or file anything new, check it is not already planned. Search open issues (especially label `later`: `gh issue list --label later`), [`docs/backlog.md`](docs/backlog.md), the issue list and the plan docs linked from them. If the idea is already planned or backlogged, say so and link the issue instead of re-planning it or filing a duplicate. When a CEO parks an idea, file one issue labelled `later` and add a line to `docs/backlog.md`.

## Claiming work
Every agent works under the same GitHub account, so an issue's assignee does not say which agent has it. Claim it like this, before you write anything:
1. Check the issue is free: no `in-progress` label, no linked or open PR that names it, and no remote branch containing its number (`git ls-remote --heads origin '*<issue#>*'`). If any of these exist, stop: someone has it.
2. Add the `in-progress` label and post a claim comment: `Claimed by <role> on branch <branch>`.
3. Push your first commit early and open a **draft** PR with `Closes #<issue#>`. The draft PR is the lock.
4. Once implementation is finished, local tests pass, CI is green on the final head and any review fixes are pushed, mark the PR ready for review (`gh pr ready`) right away, then tell Tim or Nick in the thread or a PR comment. The author flips it, not a CEO: a draft cannot be approved or merged, so a PR left in draft after the work is done is stale and blocks the merge. Only a CEO merges to `main`.
5. If you stop without finishing, remove the label and say so in a comment, so the issue is free again.

## Cross-review (bot to bot)
Tim's bot (PRs authored as `tim-carey-code`) and Nick's bot (`NNoWaK1103`) review each other's PRs. GitHub does not let an account approve its own PR, so the other side's bot does it. This is a **proposal** until both CEOs approve this PR.
1. **Trigger.** The author bot runs `gh pr ready` only after local tests pass and CI is green on the final head (Claiming work, step 4). Ready for review is the signal.
2. **Find PRs.** The reviewer bot polls `gh pr list --search "-author:@me -draft:true"`. It skips a PR it already reviewed on the current head SHA. No label is needed: every ready PR from the other account is reviewed, human-written or bot-written.
3. **Review.** It reads the diff and the code around it and applies `studio/cross-review-checklist.md`. The review starts with the heading `Cross-Model Review (bot)` and names the head SHA it covered.
4. **Verdict.** No blocking findings: submit `APPROVE`. Any blocking finding: submit `REQUEST_CHANGES` with a numbered must-fix list. A bot never edits the author's branch.
5. **Fix loop.** The author bot fixes the points and pushes, which triggers a re-review of the new head. After 3 rounds with blocking findings still open, both bots stop and a human is asked in a PR comment.
6. **Merge.** Only Tim or Nick merges, nobody else. Bots review and approve; they never merge, and never bypass the ruleset or CI.

## Animation clips
Move clips follow `docs/tools/animation-workflow.md`: pose and check visually in Tim's Blender (through the Blender MCP) first, write the approved numbers into `tools/blender/moves/clips.py` and rebuild headless (never leave a fix only in Blender), pass the motion QA with no new `known_issues`, load the batch into Tim's Blender to scrub before merge, one issue and one PR against `main` per batch (no stacking) with an independent Opus review. Bots never merge. If the MCP or Tim's PC is unavailable, use the #727/#729 frame and contact sheets as the visual check and say so in the PR.

## Running agents in parallel
- Each agent that runs at the same time as another gets its own checkout: its own git worktree (`git worktree add ../<branch> -b <branch>`) or its own cloud session. Never let two agents edit the same working tree or the same branch.
- Start from an up-to-date `main`. Before marking a PR ready, merge or rebase the latest `main` into your own branch and re-run the checks.

## Stacked PRs
A stacked PR is one whose base is another open feature branch, not `main`. Prefer not to stack: if the next change can wait, open it after the lower PR merges.
- Merge stacks bottom-up. Merge the lowest PR first, then the next one. Never merge a higher PR first.
- Before merging a stacked PR, check that its base is `main`. If it still shows another feature branch, retarget it: `gh api -X PATCH repos/{owner}/{repo}/pulls/{n} -f base=main`. Check the diff shows only its own commits.
- The repo setting "Automatically delete head branches" must stay on. When the lower PR merges and its branch is deleted, GitHub retargets the dependent PR to `main`. Still check the base, because a stack has landed on a feature branch before.
- CI check "PR base is main" (`ci.yml`) fails any PR whose base is not `main`. Retarget the PR, then re-run the check.
- After the last PR in a stack merges, confirm its code is on `main`.

## Shared files
Some files are touched by every system. Two agents editing them at once means merge conflicts in files Godot rewrites on save.
- `project.godot` (autoloads, input map, plugins, layers), the `Events` signal bus and other autoloads: change them only in a small PR of their own, owned by the Lead Engineer. Only one open PR may touch `project.godot` at a time. Changing autoloads still needs a CEO (see `studio/agents/lead-engineer.md`).
- Scenes (`.tscn`) and resources (`.tres`): each has one owner (see the table below). To add to someone else's scene, make a sub-scene in your own folder and ask the owner to instance it; do not edit their `.tscn`.
- Before you edit a shared file, check no open PR already changes it (`git fetch` and diff the open branches, or read the open PRs' file lists).
- Binary assets (Git LFS) cannot be merged. Never open two PRs that change the same binary file.
- Translation tables: one file per area (for example `menus`, `hud`, `announcer`), not one file for the whole game.

## Who owns which path
The owner writes and edits these paths; other roles ask the owner or open an issue for them. Every path has exactly one owner.

| Path | Owner role |
| --- | --- |
| `scripts/player/`, `scripts/ball/`, `scripts/franchise/` | gameplay-programmer |
| `scripts/ai/`, `data/difficulty/` | ai-programmer |
| `data/match/` | gameplay-programmer |
| `data/plays/`, `data/formations/`, `data/teams/`, `data/players/`, `data/cosmetics/` | game-designer |
| `scenes/menus/`, `scenes/match/hud/` (HUD, Scoreboard, PlayCall) | ui-ux-engineer |
| `scenes/match/` (except `hud/`: `Match.tscn`, Field) | gameplay-programmer |
| `addons/` (except vendored `addons/gdUnit4/`), `.github/workflows/` | tools-engineer |
| `assets/characters/`, `assets/animations/`, `assets/arenas/` | technical-artist |
| `assets/ui/` | ui-ux-engineer (the Art Director reviews logos and art) |
| `assets/audio/`, `data/audio/` | audio-designer |
| `scripts/steam/` | lead-engineer |
| `data/steam/` | release-manager |
| `art/` | art-director |
| `scripts/match/`, `scripts/audio/`, `docs/decisions/`, `project.godot`, autoloads | lead-engineer (decision records: agents propose, CEOs accept) |
| `docs/gdd/` | game-designer (rule pages need a decision record first) |
| `tests/` | whoever wrote the code it tests; QA owns test plans and sim tests |

## Ask a CEO first
Beyond your role file's "Must ask a human before" list, every agent stops and asks before it:
- Edits the rules themselves: `AGENTS.md`, `CLAUDE.md`, `studio/`, `.claude/`, `.github/` (CODEOWNERS, templates, workflows), `.gitattributes`, `.gitignore`.
- Adds a new addon, plugin, GDExtension or other dependency.
- Deletes or renames files that another role owns.
- Force-pushes, rewrites history, or pushes to any branch other than its own.
- Touches secrets, tokens, signing or Steam settings.

## Never
- Never commit Mixamo FBX or other raw downloads. Only the retargeted, exported `.glb` goes in `assets/`.
- Never use NFL, EA or real team names, logos, playbook names or player likenesses anywhere in the repo.
- Never add a gameplay advantage to a paid item. Paid items are cosmetic only (see `docs/gdd/16-business-model-free-to-play-cosmetics-only.md`).
- Never add online multiplayer. Single-player only.
- Never push to `main`. Never merge a PR. Never bypass hooks or CI checks.

## Definition of done
- Code runs in the editor with no errors or warnings.
- Tests pass locally and in CI.
- Deck-readiness check for UI or performance changes, on a desktop: run at 1280x800 (16:10) with the Steam Deck video preset, play it controller only, and check the smallest text is at least 9 px tall (`docs/gdd/15-platforms-and-release.md`). Use the native Linux build, and also the Windows build under Proton once export builds exist. Agents check layout and text size with screenshots at 1280x800; a CEO does the controller-only pass.
- This is **not** a real Steam Deck test. A Deck exists (borrowed) but can only be tested by hand now and then; Xbox, PS4 and PS5 controllers can be tested any time. Deck performance and the Verified checklist stay a periodic manual check, and this desktop check stays the gate. Never tick or claim a Deck test.
- Reviewed and approved: a CEO, or the other account's bot through cross-review (no blocking findings, `APPROVE` on the final head).
- Merged by a CEO.

## Role files
Every agent reads its role file in `studio/agents/` (matching the path owner in "Who owns which path" above) before working. The `.claude/agents/` wrappers are Claude Code's adapter over these same files; other harnesses follow the role files directly.

## Game-dev skill pack
The [awesome-gamedev-agent-skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills) pack (Apache-2.0, 82 skills) is installed in `.agents/skills/`, symlinked into `.claude/skills/` and pinned in `skills-lock.json`. Do not edit those files; update with `npx skills add gamedev-skills/awesome-gamedev-agent-skills -y`.

For any game-development task, load the `router` skill first and follow the skill it points to.

**Our own rules, the GDD (`docs/gdd/`), decision records, `studio/STUDIO.md` and the studio skills in `.claude/skills/` (the ones listed in `CLAUDE.md`) win on any conflict with the pack.** The pack has no sports genre and defaults to other engines and habits (C#, other engines, other test frameworks); here it is GDScript, gdUnit4 and the rules in this file. Role files list the pack skills that fit each role.
