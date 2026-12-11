# Team logos and concept art

- **Tool:** GPT image generation
- **Logged:** 2026-12-07 (the date the files were saved; generation date not recorded)
- **Prompts:** the matching section of `docs/gdd/10-teams-logos-uniforms-and-asset-prompts.md`.
  This mapping is inferred from file content and names; the exact text sent to GPT, and any seeds, were not recorded.

| Chosen output | Prompt section |
|---|---|
| `assets/ui/logos/Molten Wrecking Ball Shield.png` | Wreckers: primary logo |
| `assets/ui/logos/Riveted Molten Steel W Logo.png` | Wreckers: secondary mark |
| `assets/ui/logos/Boardwalk Bandit Raccoon Emblem.png` | Bandits: primary logo |
| `assets/ui/logos/Mischievous Raccoon Football Emblem.png` | Bandits: secondary mark |
| `art/concept/Steel Alley Wreckers Uniform Sheet-1.png` | Uniform concept sheet (Wreckers) |
| `art/concept/Boardwalk Bandits Uniform Collection-2.png` | Uniform concept sheet (Bandits) |
| `art/concept/Neon Raccoon Boardwalk Arena.png` | Home arena concept art (Bandits) |
| `art/concept/Athletic Character Turnaround Reference.png` | Base player character |

## Derived HUD logos (#528)

No new AI generation. `tools/art/make_hud_logos.py` cuts the white background off two of the logos above and scales them to 256 px for the scoreboard. They are crops of the chosen outputs, not new art.

| HUD file | Made from |
|---|---|
| `assets/ui/logos/hud/bandits.png` | `assets/ui/logos/Mischievous Raccoon Football Emblem.png` (Bandits: secondary mark) |
| `assets/ui/logos/hud/wreckers.png` | `assets/ui/logos/Riveted Molten Steel W Logo.png` (Wreckers: secondary mark) |
