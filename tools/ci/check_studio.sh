#!/usr/bin/env bash
# Checks that studio/STUDIO.md matches the repo (issue #657).
#   `@role`  must be a file in studio/agents/ and a wrapper in .claude/agents/
#   `/skill` must be a folder in .claude/skills/ with a SKILL.md
# (symlinked folders are the third-party gamedev pack, skills-lock.json, and are not studio skills)
# and every role and skill must be named in STUDIO.md, and every role file must link back to it.
# Plain bash and grep, so it runs in a second and needs no setup. Run from the repo root.
set -u
doc=studio/STUDIO.md
fail=0
err() { echo "::error file=$doc::$1"; fail=1; }

[ -f "$doc" ] || { echo "::error::$doc is missing"; exit 1; }

used_roles=$(grep -oE '`@[a-z][a-z-]*`' "$doc" | tr -d '`@' | sort -u)
used_skills=$(grep -oE '`/[a-z][a-z-]*`' "$doc" | tr -d '`/' | sort -u)

for r in $used_roles; do
  [ -f "studio/agents/$r.md" ] || err "names role @$r but studio/agents/$r.md does not exist"
done
for s in $used_skills; do
  [ -f ".claude/skills/$s/SKILL.md" ] || err "names skill /$s but .claude/skills/$s/SKILL.md does not exist"
done

for f in studio/agents/*.md; do
  r=$(basename "$f" .md)
  echo "$used_roles" | grep -qx "$r" || err "role $r exists but STUDIO.md never names @$r"
  [ -f ".claude/agents/$r.md" ] || err "role $r has no Claude Code wrapper .claude/agents/$r.md"
  grep -q 'STUDIO.md' "$f" || err "$f does not link back to STUDIO.md"
done
for d in .claude/skills/*/; do
  [ -L "${d%/}" ] && continue  # symlinks are the installed gamedev pack (.agents/skills), not studio skills
  s=$(basename "$d")
  echo "$used_skills" | grep -qx "$s" || err "skill $s exists but STUDIO.md never names /$s"
done

[ "$fail" = 0 ] && echo "studio/STUDIO.md matches studio/agents/ and .claude/skills/."
exit "$fail"
