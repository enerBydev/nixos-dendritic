{ lib, ... }:
{
  flake.modules.homeManager.zsh = {
    programs.zsh = {
      enable = true;
      autosuggestion.enable = true;
      syntaxHighlighting.enable = true;
      history = {
        size = 100000;
        save = 100000;
        ignoreDups = true;
        ignoreSpace = true;
        share = true;
      };
      initContent = lib.mkAfter ''
        if [[ -n "''${SSH_CONNECTION:-}" && -z "''${SSH_WELCOME_SHOWN:-}" ]] && (( $+commands[ssh-welcome] )); then
          export SSH_WELCOME_SHOWN=1
          ssh-welcome
        fi
      '';
    };
  };
}
