# PLANTILLA pública de hardware para enerbydev.
# El hardware real de la VM QEMU/LUKS/Btrfs actual se mantiene localmente fuera
# de git (skip-worktree) mediante scripts/use-local-hardware.sh.
# Al provisionar una máquina nueva:
#   nixos-generate-config --show-hardware-config > modules/_hardware/enerbydev.nix
#
# Esquema previsto: Btrfs (subvolúmenes @, @home, @nix) + swap en partición
# LUKS para hibernación. Ver ./common-btrfs.nix para los valores por defecto
# y la alternativa de swapfile Btrfs.
{ ... }:
{
  imports = [ ./common-btrfs.nix ];
}
