#!/usr/bin/env bash
# Valida que el runbook de provisión (`docs/public/operations.md`) separa la
# instalación de un host nuevo desde ISO/minimal (nixos-install) de la
# actualización de un host existente (nixos-rebuild switch), usa
# `scripts/use-local-hardware.sh`, no copia el hardware generado sin fusionar y
# conserva las anclas clave enlazadas desde la documentación pública.
#
# Uso: ./scripts/ci/check-provision-docs.sh [ruta-repo]
# No usa red; requiere bash/coreutils/awk.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_dir="${1:-$script_dir/../..}"
cd "$repo_dir"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

ops="docs/public/operations.md"
readme="README.md"
docs_readme="docs/public/README.md"
docs_hibernation="docs/public/storage-hibernation.md"

if [[ ! -f "$ops" ]]; then
  die "Falta '$ops': inicializa el submódulo público con 'git submodule update --init docs/public' (en CI lo hace el step 'Inicializar submódulo docs/public' de .github/workflows/ci.yml; docs/internal no es necesario)."
fi

for file in "$readme" "$docs_readme" "$docs_hibernation"; do
  [[ -f "$file" ]] || die "Falta '$file'."
done

# Extrae el contenido de una sección Markdown de nivel 2 o 3 cuyo encabezado
# coincide con la expresión regular dada (termina en el siguiente encabezado de
# nivel 1..3).
extract_section() {
  local heading_re="$1"
  awk -v re="$heading_re" '
    $0 ~ re { in_section = 1; next }
    in_section && /^#{1,3}[[:space:]]/ { exit }
    in_section { print }
  ' "$ops"
}

install_heading_re='^#{2,3}[[:space:]]+.*[Ii]nstalar un host nuevo'
update_heading_re='^#{2,3}[[:space:]]+.*[Aa]ctualizar un host existente'

install_section="$(extract_section "$install_heading_re")"
update_section="$(extract_section "$update_heading_re")"

[[ -n "$install_section" ]] \
  || die "No se encontró la sección 'Instalar un host nuevo' (encabezado nivel 2/3) en '$ops'."
[[ -n "$update_section" ]] \
  || die "No se encontró la sección 'Actualizar un host existente' (encabezado nivel 2/3) en '$ops'."

# 1. Instalación de host nuevo: montaje/clon en /mnt/etc/nixos, generación de
#    hardware con --root /mnt (o --show-hardware-config), hardware local con
#    script, nixos-install --flake y bootstrap de contraseña con nixos-enter.
grep -Fq '/mnt/etc/nixos' <<< "$install_section" \
  || die "La sección de instalación nueva no usa la ruta /mnt/etc/nixos."
grep -Eq 'git[[:space:]]+clone' <<< "$install_section" \
  || die "La sección de instalación nueva no documenta 'git clone' en /mnt/etc/nixos."

if ! grep -Eq 'nixos-generate-config[[:space:]]+--root[[:space:]]+/mnt' <<< "$install_section" \
  && ! grep -Eq 'nixos-generate-config.*--show-hardware-config|--show-hardware-config.*nixos-generate-config' <<< "$install_section"; then
  die "La sección de instalación nueva no usa 'nixos-generate-config --root /mnt' (ni '--show-hardware-config' explícito)."
fi

grep -Fq 'scripts/use-local-hardware.sh' <<< "$install_section" \
  || die "La sección de instalación nueva no referencia 'scripts/use-local-hardware.sh'."
grep -Fq -- '--allow-real-hardware' <<< "$install_section" \
  || die "La sección de instalación nueva no documenta '--allow-real-hardware' para hardware con UUIDs reales."

grep -Eq 'nixos-install[[:space:]]+--flake([[:space:]]|$)' <<< "$install_section" \
  || die "La sección de instalación nueva no contiene 'nixos-install --flake' (necesario para instalar en /mnt)."
grep -Eq 'nixos-enter[[:space:]]+--root[[:space:]]+/mnt([[:space:]]|$)' <<< "$install_section" \
  || die "La sección de instalación nueva no contiene 'nixos-enter --root /mnt' para el bootstrap de contraseña."

if grep -Eq 'nixos-rebuild[[:space:]]+switch' <<< "$install_section"; then
  die "La sección de instalación nueva contiene 'nixos-rebuild switch'; debe usar 'nixos-install --flake' (nixos-rebuild switch solo se usa al actualizar un host existente)."
fi

# 2. No copiar hardware-configuration.nix directamente sobre la plantilla
#    rastreada (debe fusionarse y pasar por use-local-hardware.sh).
copy_re='(^|[[:space:]])(sudo[[:space:]]+)?cp[[:space:]]+.*hardware-configuration\.nix.*modules/_hardware|(^|[[:space:]])(sudo[[:space:]]+)?cp[[:space:]]+.*modules/_hardware.*hardware-configuration\.nix|sudo[[:space:]]+cp[[:space:]]+hardware-configuration\.nix'
if grep -Eq "$copy_re" <<< "$install_section"; then
  die "La sección de instalación nueva copia 'hardware-configuration.nix' directamente a modules/_hardware/; debe fusionarse y pasarse por 'scripts/use-local-hardware.sh'."
fi

# 3. Actualización de un host existente: sección separada con nixos-rebuild
#    switch --flake.
grep -Eq 'nixos-rebuild[[:space:]]+switch[[:space:]]+--flake([[:space:]]|$)' <<< "$update_section" \
  || die "La sección 'Actualizar un host existente' no contiene 'nixos-rebuild switch --flake'."

# 4. Anclas clave de operations.md referenciadas desde documentación pública:
#    los encabezados deben existir y los enlaces clave deben seguir apuntando a
#    ellas (compatibilidad de enlaces existentes).
expected_anchors=(
  "1-provisionar-un-host-nuevo-y-hardware-local|^## 1\. Provisionar un host nuevo y hardware local\$"
  "fusionar-luks-swap-y-bootresumedevice-al-provisionar|^### Fusionar LUKS, swap y \`boot\.resumeDevice\` al provisionar\$"
  "bootstrap-de-contraseña-de-enerby|^### Bootstrap de contraseña de enerby\$"
)

for entry in "${expected_anchors[@]}"; do
  anchor="${entry%%|*}"
  heading_re="${entry#*|}"
  grep -Eq "$heading_re" "$ops" \
    || die "Falta en '$ops' el encabezado que genera el ancla '#$anchor' (rompería enlaces públicos existentes)."
done

grep -Fq 'operations.md#1-provisionar-un-host-nuevo-y-hardware-local' "$readme" \
  || die "'$readme' no enlaza a operations.md#1-provisionar-un-host-nuevo-y-hardware-local."
grep -Fq 'operations.md#bootstrap-de-contraseña-de-enerby' "$readme" \
  || die "'$readme' no enlaza a operations.md#bootstrap-de-contraseña-de-enerby."
grep -Fq 'operations.md#fusionar-luks-swap-y-bootresumedevice-al-provisionar' "$docs_readme" \
  || die "'$docs_readme' no enlaza a operations.md#fusionar-luks-swap-y-bootresumedevice-al-provisionar."
grep -Fq 'operations.md#fusionar-luks-swap-y-bootresumedevice-al-provisionar' "$docs_hibernation" \
  || die "'$docs_hibernation' no enlaza a operations.md#fusionar-luks-swap-y-bootresumedevice-al-provisionar."

echo "OK runbook provisión: instalación nueva con nixos-generate-config --root /mnt + scripts/use-local-hardware.sh + nixos-install --flake + nixos-enter --root /mnt sin nixos-rebuild switch; actualización de host existente con nixos-rebuild switch --flake; sin copia directa de hardware; anclas clave OK"
