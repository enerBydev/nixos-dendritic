# PLANTILLA pública de hardware para enerbydev.
# El hardware real de la VM QEMU/LUKS/Btrfs actual se mantiene localmente fuera
# de git (skip-worktree) mediante scripts/use-local-hardware.sh.
# Al provisionar una máquina nueva:
#   nixos-generate-config --show-hardware-config > modules/_hardware/enerbydev.nix
{ lib, ... }:
{
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  boot.loader.systemd-boot.enable = lib.mkDefault true;
  boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;

  fileSystems."/" = {
    device = lib.mkDefault "/dev/disk/by-label/nixos";
    fsType = lib.mkDefault "ext4";
  };
  fileSystems."/boot" = {
    device = lib.mkDefault "/dev/disk/by-label/boot";
    fsType = lib.mkDefault "vfat";
    options = [ "umask=0077" ];
  };

  swapDevices = [ ];
}
