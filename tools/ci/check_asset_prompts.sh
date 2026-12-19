#!/usr/bin/env bash
# Fails if a file added or changed under assets/ has no prompt log (issue #603).
# Every player-facing AI-made asset needs a log in art/prompts/ for the Steam AI disclosure (AGENTS.md).
#
# A file passes when one of these is true:
#   - it is a type that is not an asset on its own (*.import, *.uid, *.tres, *.gdshader, *.md, .gitkeep)
#   - its repo path, or a folder above it (at least assets/<area>/<folder>/), appears in art/prompts/
#   - its file name appears in art/prompts/ (logs often list sibling files by name)
#   - it matches a line (an exact path or a folder prefix) in tools/ci/asset_prompt_allowlist.txt
#
# Added, modified and renamed/moved files are all checked (a moved asset must have its log updated to the new path).
#
# Usage (run from anywhere in the repo):
#   tools/ci/check_asset_prompts.sh              files changed by HEAD vs its first parent (what CI checks;
#                                                on a manual workflow_dispatch run there is no merge commit,
#                                                so this is only the last commit on the branch)
#   tools/ci/check_asset_prompts.sh origin/main  files changed on this branch since origin/main
#   tools/ci/check_asset_prompts.sh --all        audit every file under assets/ (not run in CI)
set -euo pipefail
cd "$(dirname "$0")/../.."

prompts=art/prompts
allowlist=tools/ci/asset_prompt_allowlist.txt

if [ "${1:-}" = "--all" ]; then
  files=$(git ls-files assets)
else
  files=$(git diff --name-only --diff-filter=AMR "${1:-HEAD^1}"...HEAD -- assets)
fi

allowed=$(grep -vE '^\s*(#|$)' "$allowlist" 2>/dev/null || true)

is_allowed() {
  local f=$1 p
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    case "$f" in "$p"*) return 0 ;; esac
  done <<<"$allowed"
  return 1
}

has_log() {
  local f=$1 dir
  grep -rqF -- "$f" "$prompts" && return 0
  dir=$(dirname "$f")
  # folders at least three levels deep (assets/audio/sfx), never assets/ or assets/<area>/ alone
  while [ "$(echo "$dir" | tr -cd / | wc -c)" -ge 2 ]; do
    grep -rqF -- "$dir/" "$prompts" && return 0
    dir=$(dirname "$dir")
  done
  grep -rqwF -- "$(basename "$f")" "$prompts" && return 0
  return 1
}

status=0
count=0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  case "$f" in
    *.import|*.uid|*.tres|*.gdshader|*.md|*/.gitkeep) continue ;;
  esac
  count=$((count+1))
  is_allowed "$f" && continue
  has_log "$f" && continue
  echo "::error file=$f::No prompt log for $f. Add art/prompts/<type>/<name>.md that names it (see the log-asset-prompt skill), or list it in $allowlist if it is not AI-generated."
  status=1
done <<<"$files"

[ "$status" = 0 ] && echo "All $count changed asset file(s) have a prompt log or an allow-list entry."
exit "$status"
