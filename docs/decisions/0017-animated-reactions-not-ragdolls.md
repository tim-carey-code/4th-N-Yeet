# 0017: Big hits use animated reactions, not ragdolls

**Status:** proposed (Dec 2026). Issue #552. Tim has OK'd it; Nick to confirm if he wants (anything big needs both CEOs).

**Decision:** Big hits, trucks and other contact outcomes are shown with authored, paired animation clips. We do not use ragdolls (`PhysicalBoneSimulator3D`) for players. The contact contest still picks the outcome by rules (see `docs/gdd/04-field-walls-and-physics.md`); animation only shows it. Players stay kinematic `CharacterBody3D`. This holds for 7v7 and 11v11.

**Why:** Animated reactions are predictable, readable from the game camera, cheap on the CPU for 22 players, and keep animation in control of how contact feels. A ragdoll hands that control to the physics engine. No ragdoll code exists today, so nothing is removed.

**Consequences:**
- `docs/gdd/04-field-walls-and-physics.md` no longer says big hits blend into a ragdoll; it points here. `docs/gdd/13-art-animation-and-audio-pipeline.md` drops "+ ragdoll" from the reactions row.
- Big-hit "wow" comes from clips, camera, sound and hit-stop, and from Jolt on the loose ball. Future physics work must not add a `PhysicalBoneSimulator3D` to players without a new record that supersedes this one.
- Harder later: fully emergent pile-ups and physics-driven tumbles are off the table, and every reaction needs an authored clip.
