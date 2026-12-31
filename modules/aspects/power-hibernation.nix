_: {
  flake.modules.nixos.power-hibernation = { config, lib, ... }: {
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

    warnings =
      let
        resumeDevice = config.boot.resumeDevice;
        resumeIsLuksMapper = lib.hasPrefix "/dev/mapper/luks-" resumeDevice;
        resumeIsPlaceholder = lib.hasInfix "luks-swap" resumeDevice;
        hasLuksDevices = builtins.attrNames config.boot.initrd.luks.devices != [ ];
      in
      lib.optional resumeIsPlaceholder "power-hibernation: boot.resumeDevice = \"${resumeDevice}\" contiene el placeholder \"luks-swap\". Al provisionar, sustitúyelo por el mapper LUKS real de la swap (p. ej. \"/dev/mapper/luks-<uuid-swap>\") y ajusta a la vez swapDevices y fileSystems a los mappers reales."
      ++
        lib.optional (!hasLuksDevices && resumeIsLuksMapper)
          "power-hibernation: boot.initrd.luks.devices está vacío y boot.resumeDevice apunta a un mapper LUKS. nixos-generate-config no genera boot.resumeDevice ni detecta la swap LUKS para resume: fusiona explícitamente boot.initrd.luks.devices y swapDevices del hardware generado con boot.resumeDevice y los mappers reales (ver docs/public/operations.md).";
  };
}
