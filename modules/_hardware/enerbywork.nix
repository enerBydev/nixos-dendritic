# PLANTILLA de hardware para enerbywork.
# Reemplazar al provisionar con:
#   nixos-generate-config --show-hardware-config > modules/_hardware/enerbywork.nix
# Este archivo público es genérico a propósito: no contiene UUIDs reales.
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
