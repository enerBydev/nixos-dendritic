_: {
  flake.modules.homeManager.ai-agents = { pkgs, ... }: {
    programs.claude-code = {
      enable = true;
      package = pkgs.claude-code;
    };

    home.packages = [ pkgs.opencode ];
  };
}
