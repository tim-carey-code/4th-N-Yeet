#!/usr/bin/env bash
# Fails if a test file under tests/ is not covered by exactly one CI shard in .github/workflows/ci.yml.
set -euo pipefail
cd "$(dirname "$0")/../.."
paths=$(grep -E '^\s+paths: "' .github/workflows/ci.yml | sed -E 's/.*paths: "(.*)"/\1/' | tr ' ' '\n')
status=0
while IFS= read -r f; do
  n=0
  for p in $paths; do
    case "$f" in "$p"|"$p"/*) n=$((n+1)) ;; esac
  done
  if [ "$n" -ne 1 ]; then echo "::error::$f is in $n CI shards (needs exactly 1). Edit the matrix in .github/workflows/ci.yml."; status=1; fi
done < <(find tests -name '*_test.gd' | sort)
exit $status
