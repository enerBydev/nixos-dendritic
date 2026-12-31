# PLANTILLA de hardware para enerbyserver.
# Reemplazar al provisionar con:
#   nixos-generate-config --show-hardware-config > modules/_hardware/enerbyserver.nix
# Añadir allí los discos/datasets del NAS (fileSystems, swap, etc.).
# Este archivo público es genérico a propósito: no contiene UUIDs reales.
#
# NIC LAN: al provisionar, fija el nombre real de la interfaz (p. ej. `enp1s0`,
# visible con `ip -br link`) en la opción de flake-parts `dendritic.lanInterface`
# del host (`dendritic.lanInterface = "enp1s0";` en
# `modules/hosts/enerbyserver.nix`). El default `"lan0"` es un placeholder
# lógico: esta opción no crea ni renombra la interfaz por sí sola.
#
# Esquema previsto: Btrfs para el sistema (scrub periódico vía
# filesystem-btrfs) + swap en partición LUKS para hibernación opcional.
# Ver ./common-btrfs.nix para los valores por defecto y la alternativa de
# swapfile Btrfs.
{ ... }:
{
  imports = [ ./common-btrfs.nix ];
}
