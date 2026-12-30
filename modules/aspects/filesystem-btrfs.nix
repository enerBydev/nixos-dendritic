_: {
  flake.modules.nixos.filesystem-btrfs = {
    # Mantenimiento de Btrfs: scrub periódico de todos los sistemas de archivos
    # Btrfs montados (el módulo añade btrfs-progs y los módulos de initrd).
    services.btrfs.autoScrub = {
      enable = true;
      interval = "monthly";
    };
  };
}
