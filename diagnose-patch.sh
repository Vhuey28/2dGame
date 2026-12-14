#!/usr/bin/env bash
# Tells you WHY a patch does not apply: compares every file the patch touches
# against the exact pre-image blob the patch expects.
#   Usage: ./diagnose-patch.sh /path/to/campaign-passes-0-3.patch
# Run it from the root of your git checkout.
set -uo pipefail
PATCH="${1:-campaign-passes-0-3.patch}"
[ -f "$PATCH" ] || { echo "no such patch: $PATCH"; exit 1; }

TAB="$(printf '\t')"
awk '
  /^diff --git / { file = $3; sub(/^a\//, "", file) }
  /^index /      { if (file != "") { split($2, a, /\.\./); print file "\t" a[1]; file = "" } }
' "$PATCH" | while IFS="$TAB" read -r file want; do
  [ -n "$file" ] || continue
  if [ -z "$want" ]; then
    printf 'UNKNOWN   %s  (could not read the expected blob from the patch)\n' "$file"; continue
  fi
  if [ ! -f "$file" ]; then
    if [ -z "$(printf '%s' "$want" | tr -d '0')" ]; then
      printf 'new       %s  (will be created)\n' "$file"
    else
      printf 'MISSING   %s  (patch edits a file you do not have)\n' "$file"
    fi
    continue
  fi
  got=$(git hash-object "$file")
  case "$got" in
    "$want"*) printf 'match     %s\n' "$file" ;;
    *)        printf 'DIFFERS   %s\n            patch expects %s, your file is %s\n' \
                     "$file" "$want" "${got:0:7}" ;;
  esac
done
echo
echo "match/new  = applies cleanly      DIFFERS = this file is why 'patch does not apply'"
echo "MISSING    = your tree does not match the base at all (wrong branch or wrong repo)"
