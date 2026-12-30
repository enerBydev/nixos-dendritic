# PLANTILLA de hardware para enerbywork.
# Reemplazar al provisionar con:
#   nixos-generate-config --show-hardware-config > modules/_hardware/enerbywork.nix
# Este archivo público es genérico a propósito: no contiene UUIDs reales.
#
# Esquema previsto: Btrfs (subvolúmenes @, @home, @nix) + swap en partición
# LUKS para hibernación. Ajustar los mapper reales con `swapon -s` (por ejemplo
# /dev/mapper/luks-<uuid>) y conservar `boot.resumeDevice` apuntando a la swap.
#
# Alternativa con swapfile Btrfs (en lugar de partición swap):
#   swapDevices = [ { device = "/swap/swapfile"; size = 16384; } ]; # MiB
#   boot.resumeDevice = "/dev/mapper/luks-<root>";
#   boot.kernelParams = [ "resume_offset=<n>" ];
#   donde <n> = `btrfs inspect-internal map-swapfile -r /swap/swapfile`
{ lib, ... }:
{
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  boot.loader.systemd-boot.enable = lib.mkDefault true;
  boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;

  fileSystems."/" = {
    device = lib.mkDefault "/dev/mapper/luks-root";
    fsType = lib.mkDefault "btrfs";
    options = lib.mkDefault [
      "subvol=@"
      "compress=zstd"
      "noatime"
    ];
  };
  fileSystems."/home" = {
    device = lib.mkDefault "/dev/mapper/luks-root";
    fsType = lib.mkDefault "btrfs";
    options = lib.mkDefault [
      "subvol=@home"
      "compress=zstd"
      "noatime"
    ];
  };
  fileSystems."/nix" = {
    device = lib.mkDefault "/dev/mapper/luks-root";
    fsType = lib.mkDefault "btrfs";
    options = lib.mkDefault [
      "subvol=@nix"
      "compress=zstd"
      "noatime"
    ];
  };
  fileSystems."/boot" = {
    device = lib.mkDefault "/dev/disk/by-label/boot";
    fsType = lib.mkDefault "vfat";
    options = [ "umask=0077" ];
  };

  swapDevices = lib.mkDefault [
    { device = "/dev/mapper/luks-swap"; }
  ];
  boot.resumeDevice = lib.mkDefault "/dev/mapper/luks-swap";
}
