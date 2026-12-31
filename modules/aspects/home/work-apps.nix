_: {
  flake.modules.homeManager.work-apps = { pkgs, ... }: {
    home.packages = with pkgs; [
      # `libreoffice` también está en `multimedia-apps`: ambos perfiles no
      # coexisten hoy (enerbywork vs enerbypc), por lo que la duplicación
      # latente es intencional y mínima.
      libreoffice
      keepassxc
    ];
  };
}
