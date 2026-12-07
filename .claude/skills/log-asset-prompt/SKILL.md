---
name: log-asset-prompt
description: Log the prompt, tool, date and chosen output for every player-facing AI-generated asset in art/prompts/, for the Steam AI content disclosure. Use whenever an AI tool (GPT, Gemini, Meshy, AI voice or music) makes something that ships.
---

# Log an AI asset prompt

`AGENTS.md`: keep every player-facing AI-generated asset's prompt and chosen output in `art/prompts/` with date and tool. The Release Manager needs this for the Steam AI disclosure.

1. One file per asset: `art/prompts/<asset-type>/<asset-name>.md` (for example `art/prompts/logos/<team-slug>.md`).
2. Write, for each generation kept:
   ```markdown
   # <asset name>

   - **Date:** YYYY-MM-DD
   - **Tool:** <tool, model or plan; e.g. Meshy paid plan>
   - **Used in:** <path in assets/ and where it shows in game>
   - **Licence note:** <plan or licence terms that allow commercial use>

   ## Prompt
   <exact prompt text, plus any reference images by path>

   ## Chosen output
   <path to the chosen file, and why it was picked over the others>
   ```
3. Meshy: note the plan. Free-plan output is CC BY 4.0 and needs credit (`docs/gdd/13-art-animation-and-audio-pipeline.md`).
4. AI voice or music: note the licence, and flag it for the Steam disclosure. Any music or voice licence needs a human OK.
5. Do not invent or use real NFL/EA names, logos or player likenesses in prompts.
6. Logos, team names, uniforms and arena looks need a CEO sign-off before they count as final.
