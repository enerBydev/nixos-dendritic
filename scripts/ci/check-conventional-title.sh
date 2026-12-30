#!/usr/bin/env bash
# Valida que el título del PR siga Conventional Commits.
set -euo pipefail
title="${PR_TITLE:?PR_TITLE no definido}"
pattern='^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\([a-z0-9._/-]+\))?!?: .+'
if [[ "$title" =~ $pattern ]]; then
  echo "OK título convencional: $title"
else
  echo "ERROR: el título del PR no sigue Conventional Commits: $title" >&2
  echo "Ejemplos: 'feat(enerbydev): añade toolchain de Rust', 'fix(server): corrige puerto de Loki'" >&2
  exit 1
fi
