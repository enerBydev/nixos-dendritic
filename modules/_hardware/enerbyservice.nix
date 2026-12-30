# PLANTILLA de hardware para enerbyservice (VPS).
# Reemplazar al provisionar con:
#   nixos-generate-config --show-hardware-config > modules/_hardware/en erbyservice.nix
# Se asume BIOS/GRUB + ext4 por compatibilidad con VPS; ajustar al proveedor.
{ lib, ... }:
{
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  boot.loader.grub.enable = lib.mkDefault true;
  boot.loader.grub.device = lib.mkDefault "/dev/vda";
  boot.loader.grub.useOSProber = lib.mkDefault false;

  fileSystems."/" = {
    device = lib.mkDefault "/dev/vda1";
    fsType = lib.mkDefault "ext4";
  };

  swapDevices = [ ];
}
