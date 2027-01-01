#!/usr/bin/env bash
# Comprueba que todos los labels referenciados por las plantillas de issues
# (`.github/ISSUE_TEMPLATE/*.yml`) y `.github/dependabot.yml` están definidos
# en `scripts/github/configure-branch-protection.sh`, que es el script que los
# crea/actualiza y verifica en GitHub.
#
# Uso: ./scripts/ci/check-github-labels.sh [ruta-repo]
# No requiere red, `gh` ni `jq`: solo awk/grep/sort de coreutils.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_dir="${1:-$script_dir/../..}"
cd "$repo_dir"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

config_script="scripts/github/configure-branch-protection.sh"
dependabot_file=".github/dependabot.yml"
template_dir=".github/ISSUE_TEMPLATE"

[[ -f "$config_script" ]] || die "Falta '$config_script'."
[[ -f "$dependabot_file" ]] || die "Falta '$dependabot_file'."
[[ -d "$template_dir" ]] || die "Falta el directorio '$template_dir'."

mapfile -t template_files < <(
  find "$template_dir" -maxdepth 1 -type f \( -name '*.yml' -o -name '*.yaml' \) | sort
)
((${#template_files[@]} > 0)) \
  || die "No hay plantillas YAML en '$template_dir'."

# Extrae los labels definidos en el script de gobierno: tanto las entradas del
# array `labels=( "nombre|color|descripción" ... )` como llamadas directas
# `create_label "nombre" ...`.
mapfile -t defined_labels < <(
  awk '
    function add_item(item) {
      sub(/\|.*$/, "", item)
      if (item != "") print item
    }
    FNR == 1 {
      in_labels = 0
    }
    /^[[:space:]]*labels=\(/ {
      in_labels = 1
      line = $0
      sub(/^[[:space:]]*labels=\(/, "", line)
      if (line ~ /^[[:space:]]*\)/) {
        in_labels = 0
        next
      }
      while (match(line, /"[^"]+"/)) {
        add_item(substr(line, RSTART + 1, RLENGTH - 2))
        line = substr(line, RSTART + RLENGTH)
      }
      next
    }
    in_labels {
      if ($0 ~ /^[[:space:]]*\)/) {
        in_labels = 0
        next
      }
      line = $0
      while (match(line, /"[^"]+"/)) {
        add_item(substr(line, RSTART + 1, RLENGTH - 2))
        line = substr(line, RSTART + RLENGTH)
      }
      next
    }
    /^[[:space:]]*create_label[[:space:]]+"/ {
      line = $0
      sub(/^[[:space:]]*create_label[[:space:]]+"/, "", line)
      sub(/".*$/, "", line)
      if (line != "" && line !~ /\$/) print line
    }
  ' "$config_script"
)
((${#defined_labels[@]} > 0)) \
  || die "No se encontraron labels definidos en '$config_script'."

declare -A defined=()
for label in "${defined_labels[@]}"; do
  defined["$label"]=1
done

# Extrae los labels referenciados en YAML: listas en flujo (`labels: ["a", "b"]`)
# y listas en bloque (`labels:` seguido de `- a`). Ignora comentarios y comillas.
extract_referenced_labels() {
  awk '
    function clean(raw,    s, i, n, c, q, out) {
      sub(/^[[:space:]]+/, "", raw)
      sub(/[[:space:]]+$/, "", raw)
      q = ""
      out = ""
      n = length(raw)
      for (i = 1; i <= n; i++) {
        c = substr(raw, i, 1)
        if (q != "") {
          if (c == q) {
            q = ""
            continue
          }
          if (c == "\\" && q == "\"" && i < n) {
            i++
            out = out substr(raw, i, 1)
            continue
          }
          out = out c
        } else if (c == "\"" || c == "\047") {
          q = c
        } else if (c == "#" && (i == 1 || substr(raw, i - 1, 1) ~ /[[:space:]]/)) {
          break
        } else {
          out = out c
        }
      }
      sub(/^[[:space:]]+/, "", out)
      sub(/[[:space:]]+$/, "", out)
      return out
    }
    function emit_flow_items(text,    i, n, c, buf, item) {
      buf = ""
      n = length(text)
      for (i = 1; i <= n; i++) {
        c = substr(text, i, 1)
        if (c == ",") {
          item = clean(buf)
          if (item != "") printf "%s:%d\t%s\n", FILENAME, FNR, item
          buf = ""
        } else {
          buf = buf c
        }
      }
      item = clean(buf)
      if (item != "") printf "%s:%d\t%s\n", FILENAME, FNR, item
    }
    FNR == 1 {
      in_block = 0
    }
    /^[[:space:]]*labels:[[:space:]]*/ {
      line = $0
      match(line, /^[[:space:]]*/)
      indent = RLENGTH
      sub(/^[[:space:]]*labels:[[:space:]]*/, "", line)
      if (line ~ /^\[/) {
        sub(/^\[/, "", line)
        sub(/\].*$/, "", line)
        emit_flow_items(line)
        in_block = 0
      } else if (line == "" || line ~ /^#/) {
        in_block = 1
        block_indent = indent
      } else {
        # Valor escalar inesperado para `labels:`; se ignora.
        in_block = 0
      }
      next
    }
    in_block {
      if ($0 ~ /^[[:space:]]*$/ || $0 ~ /^[[:space:]]*#/) {
        next
      }
      match($0, /^[[:space:]]*/)
      indent = RLENGTH
      if (indent <= block_indent) {
        in_block = 0
        next
      }
      if ($0 ~ /^[[:space:]]*-[[:space:]]+/) {
        item = $0
        sub(/^[[:space:]]*-[[:space:]]+/, "", item)
        item = clean(item)
        if (item != "") printf "%s:%d\t%s\n", FILENAME, FNR, item
      }
    }
  ' "$@"
}

mapfile -t referenced_rows < <(
  extract_referenced_labels "${template_files[@]}" "$dependabot_file"
)

missing_rows=()
referenced_names=()
declare -A seen_referenced=()
for row in "${referenced_rows[@]}"; do
  origin="${row%%$'\t'*}"
  label="${row#*$'\t'}"
  [[ -n "$label" ]] || continue
  if [[ -z "${seen_referenced[$label]+x}" ]]; then
    seen_referenced["$label"]=1
    referenced_names+=("$label")
  fi
  if [[ -z "${defined[$label]+x}" ]]; then
    missing_rows+=("$label ($origin)")
  fi
done

if ((${#missing_rows[@]} > 0)); then
  echo "ERROR: labels referenciados que no define '$config_script':" >&2
  printf '%s\n' "${missing_rows[@]}" | sort >&2
  echo "Añádelos al array labels=(...) de '$config_script' (o corrige la plantilla/Dependabot)." >&2
  exit 1
fi

mapfile -t referenced_names < <(printf '%s\n' "${referenced_names[@]}" | sort -u)
summary=""
for label in "${referenced_names[@]}"; do
  summary+="${summary:+, }${label}"
done
echo "OK labels GitHub: ${#referenced_names[@]} referenciados (${summary}) definidos en ${config_script} (${#defined_labels[@]} definidos)"
