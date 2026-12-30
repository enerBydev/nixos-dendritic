_: {
  flake.modules.nixos.base = { lib, ... }: {
    nix.settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      auto-optimise-store = true;
      trusted-users = [
        "root"
        "@wheel"
      ];
    };

    # claude-code (CLI/IA presente en todos los hosts) es unfree.
    nixpkgs.config.allowUnfree = true;

    # Defaults comunes; los hosts pueden sobrescribir con valor normal.
    time.timeZone = lib.mkDefault "America/Matamoros";
    i18n.defaultLocale = lib.mkDefault "es_MX.UTF-8";
    console.keyMap = lib.mkDefault "la-latin1";

    system.stateVersion = "26.11";
  };
}
