_: {
  flake.modules.homeManager.dev-cli = { pkgs, ... }: {
    programs.gh = {
      enable = true;
      settings.git_protocol = "ssh";
    };

    programs.worktrunk = {
      enable = true;
      enableZshIntegration = true;
      settings = {
        skip-shell-integration-prompt = true;
      };
      # Integración con Claude Code (hooks de worktree, seguimiento de
      # actividad, statusline y skill /wt-switch-create). configurationSkill
      # queda desactivada porque `settings` ya gestiona config.toml.
      claudeCodeIntegration.enable = true;
    };

    home.packages = with pkgs; [
      jq
      yq
      ripgrep
      fd
      bat
      eza
      tealdeer
      lazygit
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
