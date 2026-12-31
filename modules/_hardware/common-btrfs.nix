# Módulo común de hardware Btrfs para los hosts con disco raíz LUKS + Btrfs.
#
# No se importa automáticamente (import-tree ignora rutas con `_`); cada
# plantilla `modules/_hardware/<host>.nix` decide importarlo y puede
# sobrescribir cualquier valor con datos reales (UUIDs, labels, dispositivos).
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
  boot = {
    loader = {
      systemd-boot.enable = lib.mkDefault true;
      efi.canTouchEfiVariables = lib.mkDefault true;
    };
    resumeDevice = lib.mkDefault "/dev/mapper/luks-swap";
  };

  fileSystems = {
    "/" = {
      device = lib.mkDefault "/dev/mapper/luks-root";
      fsType = lib.mkDefault "btrfs";
      # Prioridad normal (sin mkDefault): NixOS añade "x-initrd.mount" a `/`
      # y `/nix` con prioridad normal porque son necesarios para el arranque;
      # con mkDefault estas opciones se perderían en la fusión de listas.
      options = [
        "subvol=@"
        "compress=zstd"
        "noatime"
      ];
    };
    "/home" = {
      device = lib.mkDefault "/dev/mapper/luks-root";
      fsType = lib.mkDefault "btrfs";
      options = [
        "subvol=@home"
        "compress=zstd"
        "noatime"
      ];
    };
    "/nix" = {
      device = lib.mkDefault "/dev/mapper/luks-root";
      fsType = lib.mkDefault "btrfs";
      options = [
        "subvol=@nix"
        "compress=zstd"
        "noatime"
      ];
    };
    "/boot" = {
      device = lib.mkDefault "/dev/disk/by-label/boot";
      fsType = lib.mkDefault "vfat";
      options = lib.mkDefault [ "umask=0077" ];
    };
  };

  swapDevices = lib.mkDefault [
    { device = "/dev/mapper/luks-swap"; }
  ];
}
