_: {
  flake.modules.nixos.power-hibernation = { config, ... }: {
    # NixOS 26.11 usa systemd en initrd (el initrd scripted fue eliminado) y
    # añade `resume=<boot.resumeDevice>` a kernelParams automáticamente. Para
    # hibernar hace falta que el hardware defina boot.resumeDevice:
    #   - swap en partición LUKS: /dev/mapper/luks-<uuid> (coincide con fstab)
    #   - swapfile Btrfs: /dev/mapper/luks-<root> + resume_offset en
    #     boot.kernelParams (btrfs inspect-internal map-swapfile -r /swapfile)
    assertions = [
      {
        assertion = config.boot.resumeDevice != "";
        message = "power-hibernation requiere boot.resumeDevice en modules/_hardware/<host>.nix (partición swap LUKS o swapfile Btrfs con resume_offset).";
      }
    ];
  };
}
