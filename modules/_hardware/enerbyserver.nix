# PLANTILLA de hardware para enerbyserver.
# Reemplazar al provisionar con:
#   nixos-generate-config --show-hardware-config > modules/_hardware/enerbyserver.nix
# Añadir allí los discos/datasets del NAS (fileSystems, swap, etc.).
# Este archivo público es genérico a propósito: no contiene UUIDs reales.
#
# Esquema previsto: Btrfs para el sistema (scrub periódico vía
# filesystem-btrfs) + swap en partición LUKS para hibernación opcional.
# Ver ./common-btrfs.nix para los valores por defecto y la alternativa de
# swapfile Btrfs.
{ ... }:
{
  imports = [ ./common-btrfs.nix ];
}
