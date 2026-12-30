_: {
  flake.modules.homeManager.cli-core = {
    programs = {
      starship = {
        enable = true;
        enableZshIntegration = true;
      };
      zoxide = {
        enable = true;
        enableZshIntegration = true;
      };
      fzf = {
        enable = true;
        enableZshIntegration = true;
        # Atuin gestiona Ctrl-R; evitamos el conflicto con el widget de historial de fzf.
        historyWidget.command = "";
      };
      broot = {
        enable = true;
        enableZshIntegration = true;
      };
      atuin = {
        enable = true;
        enableZshIntegration = true;
      };
      yazi = {
        enable = true;
        enableZshIntegration = true;
      };
      carapace = {
        enable = true;
        enableZshIntegration = true;
      };
      direnv = {
        enable = true;
        enableZshIntegration = true;
        nix-direnv.enable = true;
      };
    };
  };
}
