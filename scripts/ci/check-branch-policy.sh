#!/usr/bin/env bash
# Política de ramas del repo:
#   feature|fix|docs|style|refactor|perf|test|build|ci|chore|experiment|dependabot/* -> dev
#   sync/main-to-dev-*   -> dev (back-merge)
#   dev                  -> qa/staging (QA temporal)
#   qa/staging           -> main (estable)
#   hotfix/*             -> main (y back-merge main -> dev)
#   release-please--branches--main* -> main (bot de versionado)
set -euo pipefail

base="${BASE_REF:?BASE_REF no definido}"
head="${HEAD_REF:?HEAD_REF no definido}"

case "$base" in
  dev)
    pattern='^((feature|fix|docs|style|refactor|perf|test|build|ci|chore|experiment|dependabot)/.+|sync/main-to-dev-.+)$'
    ;;
  qa/staging)
    pattern='^dev$'
    ;;
  main)
    pattern='^(qa/staging|hotfix/.+|release-please--branches--main.*)$'
    ;;
  *)
    echo "Base '$base' no sujeta a política estricta; se omite validación."
    exit 0
    ;;
esac

if [[ "$head" =~ $pattern ]]; then
  echo "OK política de ramas: $head -> $base"
else
  echo "ERROR: combinación de ramas no permitida: '$head -> $base'." >&2
  echo "Flujo permitido:" >&2
  echo "  dev <- feature|fix|docs|style|refactor|perf|test|build|ci|chore|experiment|dependabot/* o sync/main-to-dev-*" >&2
  echo "  qa/staging <- dev; main <- qa/staging|hotfix/*|release-please--branches--main*" >&2
  exit 1
fi
