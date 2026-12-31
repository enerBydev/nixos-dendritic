# PLANTILLA de hardware para enerbywork.
# Reemplazar al provisionar con:
#   nixos-generate-config --show-hardware-config > modules/_hardware/enerbywork.nix
# Este archivo público es genérico a propósito: no contiene UUIDs reales.
#
# Esquema previsto: Btrfs (subvolúmenes @, @home, @nix) + swap en partición
# LUKS para hibernación. Ver ./common-btrfs.nix para los valores por defecto
# y la alternativa de swapfile Btrfs.
{ ... }:
{
  imports = [ ./common-btrfs.nix ];
}
