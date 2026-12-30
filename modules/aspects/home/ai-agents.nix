_: {
  flake.modules.homeManager.ai-agents = { pkgs, ... }: {
    home.packages = [
      pkgs.opencode
      pkgs.claude-code
    ];
  };
}
