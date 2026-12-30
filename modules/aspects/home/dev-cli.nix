_: {
  flake.modules.homeManager.dev-cli = { pkgs, ... }: {
    home.packages = with pkgs; [
      jq
      yq
      ripgrep
      fd
      bat
      eza
      tealdeer
      lazygit
      gh
      just
      nil
      nixd
      nixfmt
      statix
      deadnix
      httpie
    ];
  };
}
