# PLANTILLA de hardware para enerbyserver.
# Reemplazar al provisionar con:
#   nixos-generate-config --show-hardware-config > modules/_hardware/enerbyserver.nix
# Añadir allí los discos/datasets del NAS (fileSystems, swap, etc.).
# Este archivo público es genérico a propósito: no contiene UUIDs reales.
#
# Esquema previsto: Btrfs para el sistema (scrub periódico vía
# filesystem-btrfs) + swap en partición LUKS para hibernación opcional.
# Ajustar los mapper reales con `swapon -s` y conservar `boot.resumeDevice`.
#
# Alternativa con swapfile Btrfs:
#   swapDevices = [ { device = "/swap/swapfile"; size = 16384; } ]; # MiB
#   boot.resumeDevice = "/dev/mapper/luks-<root>";
#   boot.kernelParams = [ "resume_offset=<n>" ];  # btrfs inspect-internal map-swapfile -r /swap/swapfile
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
