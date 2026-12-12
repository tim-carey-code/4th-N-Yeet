# 0018: Match the reference game's feel through clean-room specs, never its code or assets

**Status:** proposed (Dec 2026). Issue #605. Legal call: needs both CEOs.

**Decision:** We may study the arcade football game we keep IP distance from (`docs/gdd/18-things-we-might-have-overlooked-risks-and-legal.md`), its community decompilation and our own copy of its disc to match how it *feels*: movement, moves, contact, timing and AI. We copy behaviour and numbers, never expression. The rules:

- **Codename.** In this repo, its issues and its PRs the game is called **REF**. Its title, its publisher, the decompilation's name or link, and our disc files do not appear here. Issues may cite a REF source file name (for example `AnimMomentum.cpp`) so the spec author knows where to read.
- **Two roles per system.** A *spec author* reads the decompilation and the disc data and writes a spec. An *implementer* builds from the spec only, and never opens the decompilation for that system. The same agent or person never does both for one system. The issue for each spec names its author, and the issues that build from it name a different owner.
- **What a spec may hold:** behaviour in plain words, state diagrams, timings, speeds, odds and other numbers, each tagged with its source (code, disc table or measured) and the decompilation commit it was read from. It may not hold REF source code, pseudo-code that follows that code line by line, or translated code in any language.
- **Where specs live.** In a private notes repo outside 4th N Yeet, readable by the CEOs and the agents working on the rollout. Only the final numbers reach this repo, as `.tres` data (decision 0009), with a one-line note naming the spec they came from.
- **Disc data.** Extracted disc files are read for numbers and timings only. No REF model, texture, animation, sound, text or menu is imported, retargeted, traced or committed. Every clip we ship is authored in-house (`assets/animations/moves_batch2.md` shows how).
- **Reference footage.** Captures of REF for measuring stay outside this repo and are never shared publicly.
- **What "matching" means.** A system matches when our drills pass the feel-diff report within its tolerances (phase 2 of the rollout, #650). The goal is the same feel, not the same code, and a CEO's feel sign-off is still the final gate.

**Why:** Game mechanics, timings and numbers can be matched; code, art and animation are the original's copyrighted expression, and the name is a trademark (`docs/gdd/18`). This repo is public, so anything that slips in is published. Keeping a written split between reading and building is the standard way to show our code was written independently, and it lets the team use the decompilation without putting the game at risk.

**Consequences:**
- Every rollout issue (#605 to #649, tracked in #650) follows these rules. Phase 1 spec issues must name their author before work starts, and phases 3 to 8 must be owned by someone else.
- Reviewers (`studio/cross-review-checklist.md` and the `review-pr` skill) should block a PR that adds REF code, REF names, a decompilation link or extracted data. A later PR can add that line to the checklist; it is not changed here.
- Work is slower than porting: every number needs a spec, and some must be measured because the decompilation has not named them yet.
- A lawyer should look at this before launch, along with the other legal items in `docs/gdd/18`. If they advise something stricter, a new record supersedes this one.
- Works the same for 7v7 and 11v11.
